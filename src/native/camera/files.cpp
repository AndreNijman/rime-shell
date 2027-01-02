// The two kinds of file a photo is kept as: a JPEG, and a DNG with all of its light.
#include "photo.h"
#include <cstdio>
#include <cstring>
#include <ctime>
#include <fcntl.h>
#include <memory>
#include <stdexcept>
#include <unistd.h>
#include <jpeglib.h>

namespace rime {

namespace {
// TIFF's own directory, which both EXIF and DNG are made of. Little endian.
struct Tiff {
    struct Entry { uint16_t tag, type; uint32_t count; std::vector<uint8_t> data; };
    std::vector<Entry> entries;
    static void put16(std::vector<uint8_t> &o, uint32_t v) { o.push_back(uint8_t(v)); o.push_back(uint8_t(v >> 8)); }
    static void put32(std::vector<uint8_t> &o, uint32_t v) { put16(o, v & 0xffff); put16(o, v >> 16); }
    Entry &add(uint16_t tag, uint16_t type, uint32_t count) { entries.push_back({ tag, type, count, {} }); return entries.back(); }
    void text(uint16_t tag, const std::string &s) { auto &e = add(tag, 2, uint32_t(s.size() + 1)); e.data.assign(s.begin(), s.end()); e.data.push_back(0); }
    void bytes(uint16_t tag, uint16_t type, std::vector<uint8_t> v) { auto &e = add(tag, type, uint32_t(v.size())); e.data = std::move(v); }
    void shorts(uint16_t tag, const std::vector<uint32_t> &v) { auto &e = add(tag, 3, uint32_t(v.size())); for (auto x : v) put16(e.data, x); }
    void longs(uint16_t tag, const std::vector<uint32_t> &v) { auto &e = add(tag, 4, uint32_t(v.size())); for (auto x : v) put32(e.data, x); }
    void ratio(uint16_t tag, const std::vector<double> &v, bool sign = false)
    {
        auto &e = add(tag, sign ? 10 : 5, uint32_t(v.size()));
        for (double x : v) {
            // 1/125 as itself, everything else in enough steps.
            const double a = std::fabs(x);
            if (a > 0 && a < 0.4 && std::fabs(1 / a - std::round(1 / a)) < 0.02 / a * 0.5) { put32(e.data, uint32_t(x < 0 ? -1 : 1)); put32(e.data, uint32_t(std::lround(1 / a))); }
            else { const int32_t den = a > 2000 ? 100 : 1000000; put32(e.data, uint32_t(int32_t(std::llround(x * den)))); put32(e.data, uint32_t(den)); }
        }
    }
    // The directory and what didn't fit in it, as it will stand at `at` in the file.
    std::vector<uint8_t> bake(uint32_t at)
    {
        std::sort(entries.begin(), entries.end(), [](const Entry &a, const Entry &b) { return a.tag < b.tag; });
        std::vector<uint8_t> dir, rest;
        const uint32_t after = at + 2 + uint32_t(entries.size()) * 12 + 4;
        put16(dir, uint32_t(entries.size()));
        for (const Entry &e : entries) {
            put16(dir, e.tag); put16(dir, e.type); put32(dir, e.count);
            if (e.data.size() <= 4) { std::vector<uint8_t> d = e.data; d.resize(4); dir.insert(dir.end(), d.begin(), d.end()); }
            else { put32(dir, after + uint32_t(rest.size())); rest.insert(rest.end(), e.data.begin(), e.data.end()); if (rest.size() % 2) rest.push_back(0); }
        }
        put32(dir, 0);
        dir.insert(dir.end(), rest.begin(), rest.end());
        return dir;
    }
};

std::string clock(int64_t ms, int zone)
{
    const std::time_t t = std::time_t(ms / 1000 + zone * 60);
    std::tm tm{};
    gmtime_r(&t, &tm);
    char s[32];
    std::strftime(s, sizeof s, "%Y:%m:%d %H:%M:%S", &tm);
    return s;
}

void exposure(Tiff &t, const Exif &e)
{
    t.ratio(0x829a, { e.exposureUs / 1e6 });
    if (e.lens.fnumber > 0) t.ratio(0x829d, { e.lens.fnumber });
    t.shorts(0x8827, { uint32_t(std::clamp(e.iso, 1.0, 65535.0)) });
    t.bytes(0x9000, 7, { '0', '2', '3', '2' });
    const std::string when = clock(e.takenMs, e.zoneMinutes);
    t.text(0x9003, when); t.text(0x9004, when);
    char zone[16];
    std::snprintf(zone, sizeof zone, "%c%02d:%02d", e.zoneMinutes < 0 ? '-' : '+', std::abs(e.zoneMinutes) / 60 % 24, std::abs(e.zoneMinutes) % 60);
    t.text(0x9010, zone); t.text(0x9011, zone);
    char part[8];
    std::snprintf(part, sizeof part, "%03d", int(e.takenMs % 1000));
    t.text(0x9291, part);
    t.ratio(0x9204, { e.ev }, true);
    if (e.lens.focal > 0) t.ratio(0x920a, { e.lens.focal });
    t.ratio(0xa404, { e.zoom });
    if (e.lens.focal35 > 0) t.shorts(0xa405, { uint32_t(std::lround(e.lens.focal35 * e.zoom)) });
    t.shorts(0xa406, { uint32_t(e.night ? 3 : 0) });
}

// Whole or not at all: a file that is half written never has the photo's name.
class Out {
public:
    explicit Out(const std::string &path) : path(path), part(path + ".part")
    {
        const int fd = ::open(part.c_str(), O_CREAT | O_TRUNC | O_WRONLY | O_CLOEXEC, 0644);
        f = fd < 0 ? nullptr : ::fdopen(fd, "wb");
        if (!f) throw std::runtime_error("the photo can't be written to " + path);
    }
    ~Out() { if (f) { std::fclose(f); ::unlink(part.c_str()); } }
    void write(const void *p, size_t n) { if (n && std::fwrite(p, 1, n, f) != n) throw std::runtime_error("there is no room left for the photo"); }
    void done()
    {
        const bool good = std::fflush(f) == 0 && ::fsync(::fileno(f)) == 0;
        std::fclose(f); f = nullptr;
        if (!good || ::rename(part.c_str(), path.c_str())) { ::unlink(part.c_str()); throw std::runtime_error("there is no room left for the photo"); }
    }
    std::string path, part;
    FILE *f = nullptr;
};
}

void writeWhole(const std::string &path, const std::vector<uint8_t> &bytes) { Out out(path); out.write(bytes.data(), bytes.size()); out.done(); }

// EXIF as every format holds it: a TIFF without pictures.
std::vector<uint8_t> exifOf(const Exif &e)
{
    // The size of the inner directory's place is only known once the outer one is laid out.
    std::vector<uint8_t> tiff;
    for (uint32_t inner = 0, round = 0; round < 2; round++) {
        Tiff t, x;
        t.text(0x010f, e.lens.make.empty() ? "Rime" : e.lens.make); t.text(0x0110, e.lens.model.empty() ? "Camera" : e.lens.model);
        t.shorts(0x0112, { 1 }); t.text(0x0131, "Rime Camera"); t.text(0x0132, clock(e.takenMs, e.zoneMinutes));
        t.longs(0x8769, { inner });
        const auto outer = t.bake(8);
        inner = 8 + uint32_t(outer.size());
        exposure(x, e);
        x.shorts(0xa001, { 1 }); x.longs(0xa002, { uint32_t(e.w) }); x.longs(0xa003, { uint32_t(e.h) });
        tiff = { 'I', 'I', 42, 0, 8, 0, 0, 0 };
        tiff.insert(tiff.end(), outer.begin(), outer.end());
        const auto in = x.bake(inner);
        tiff.insert(tiff.end(), in.begin(), in.end());
    }
    return tiff;
}

// parts: 3 for a picture, 1 for a grey map. `notes` are whole markers' contents, with the marker's own number first.
std::vector<uint8_t> packJpeg(const Picture &p, int parts, int quality, const std::vector<std::vector<uint8_t>> &notes)
{
    unsigned char *mem = nullptr; unsigned long size = 0;
    jpeg_compress_struct c;
    jpeg_error_mgr err;
    c.err = jpeg_std_error(&err);
    err.error_exit = [](j_common_ptr info) { char s[JMSG_LENGTH_MAX]; info->err->format_message(info, s); throw std::runtime_error(std::string("the photo can't be packed: ") + s); };
    jpeg_create_compress(&c);
    const std::unique_ptr<jpeg_compress_struct, void (*)(jpeg_compress_struct *)> held(&c, [](jpeg_compress_struct *j) { jpeg_destroy_compress(j); });
    jpeg_mem_dest(&c, &mem, &size);
    c.image_width = JDIMENSION(p.w); c.image_height = JDIMENSION(p.h); c.input_components = parts; c.in_color_space = parts == 3 ? JCS_RGB : JCS_GRAYSCALE;
    jpeg_set_defaults(&c);
    jpeg_set_quality(&c, quality, TRUE);
    if (parts == 3 && quality >= 90) for (int i = 0; i < 3; i++) c.comp_info[i].h_samp_factor = c.comp_info[i].v_samp_factor = 1;      // colour as sharp as brightness
    c.dct_method = JDCT_ISLOW; c.optimize_coding = TRUE; c.write_JFIF_header = FALSE;
    jpeg_start_compress(&c, TRUE);
    for (const auto &n : notes) jpeg_write_marker(&c, JPEG_APP0 + n[0], n.data() + 1, unsigned(n.size() - 1));
    while (c.next_scanline < c.image_height) {
        JSAMPROW row = const_cast<JSAMPROW>(&p.rgb[size_t(c.next_scanline) * size_t(p.w) * size_t(parts)]);
        jpeg_write_scanlines(&c, &row, 1);
    }
    jpeg_finish_compress(&c);
    const std::unique_ptr<unsigned char, void (*)(void *)> bytes(mem, std::free);
    return { mem, mem + size };
}

namespace {
std::vector<uint8_t> note(int app, const std::string &head, const std::vector<uint8_t> &body = {})
{
    std::vector<uint8_t> o{ uint8_t(app) };
    o.insert(o.end(), head.begin(), head.end());
    o.insert(o.end(), body.begin(), body.end());
    return o;
}
void big32(std::vector<uint8_t> &o, uint32_t v) { for (int s = 24; s >= 0; s -= 8) o.push_back(uint8_t(v >> s)); }
const std::string kXmp = std::string("http://ns.adobe.com/xap/1.0/") + '\0', kIso = std::string("urn:iso:std:iso:ts:21496:-1") + '\0';
}

// An ordinary JPEG. Where the lights were brighter than it can say, a map of how
// much follows it, as Ultra HDR and ISO 21496-1 have it: a screen with light to
// spare shows them, and any other shows the ordinary picture.
void writeJpeg(const std::string &path, const Finished &f, const Exif &e, int quality)
{
    const std::vector<uint8_t> exif = note(1, std::string("Exif") + '\0' + '\0', exifOf(e));
    if (f.brighter.empty()) return writeWhole(path, packJpeg(f.picture, 3, quality, { exif }));

    char words[1400];
    // The map: 0 to `most` stops, in a straight line.
    std::snprintf(words, sizeof words, "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description xmlns:hdrgm=\"http://ns.adobe.com/hdr-gain-map/1.0/\" hdrgm:Version=\"1.0\" "
                  "hdrgm:GainMapMin=\"0\" hdrgm:GainMapMax=\"%.6f\" hdrgm:Gamma=\"1\" hdrgm:OffsetSDR=\"0.015625\" hdrgm:OffsetHDR=\"0.015625\" hdrgm:HDRCapacityMin=\"0\" hdrgm:HDRCapacityMax=\"%.6f\" hdrgm:BaseRenditionIsHDR=\"False\"/></rdf:RDF></x:xmpmeta>",
                  double(f.most), double(f.most));
    std::vector<uint8_t> numbers{ 0, 0, 0, 0, 0 };      // versions, and one channel in the picture's own colours
    const auto part = [&](double v) { big32(numbers, uint32_t(std::lround(v * 1000000))); big32(numbers, 1000000); };
    part(0); part(double(f.most));                      // the screen's light to spare: none for the picture, all of it for the map
    part(0); part(double(f.most)); part(1); part(0.015625); part(0.015625);
    Picture map; map.w = f.hw; map.h = f.hh; map.rgb = f.brighter;
    const std::vector<uint8_t> second = packJpeg(map, 1, 88, { note(1, kXmp + words), note(2, kIso, numbers) });

    std::snprintf(words, sizeof words, "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description xmlns:Container=\"http://ns.google.com/photos/1.0/container/\" "
                  "xmlns:Item=\"http://ns.google.com/photos/1.0/container/item/\" xmlns:hdrgm=\"http://ns.adobe.com/hdr-gain-map/1.0/\" hdrgm:Version=\"1.0\"><Container:Directory><rdf:Seq>"
                  "<rdf:li rdf:parseType=\"Resource\"><Container:Item Item:Semantic=\"Primary\" Item:Mime=\"image/jpeg\"/></rdf:li>"
                  "<rdf:li rdf:parseType=\"Resource\"><Container:Item Item:Semantic=\"GainMap\" Item:Mime=\"image/jpeg\" Item:Length=\"%zu\"/></rdf:li></rdf:Seq></Container:Directory></rdf:Description></rdf:RDF></x:xmpmeta>", second.size());
    const std::vector<uint8_t> xmp = note(1, kXmp + words), iso = note(2, kIso, { 0, 0, 0, 0 });
    // Where the second picture stands (CIPA DC-007), counted from this marker's own header.
    const uint32_t before = 2 + uint32_t(4 + exif.size() - 1) + uint32_t(4 + xmp.size() - 1) + uint32_t(4 + iso.size() - 1) + 8;
    const auto index = [&](uint32_t first) {
        std::vector<uint8_t> o{ 'M', 'M', 0, 42 };
        big32(o, 8);
        const auto entry = [&](uint8_t low, uint8_t type, uint32_t count, uint32_t value) { o.push_back(0xb0); o.push_back(low); o.push_back(0); o.push_back(type); big32(o, count); big32(o, value); };
        o.push_back(0); o.push_back(3);
        entry(0, 7, 4, 0x30313030); entry(1, 4, 1, 2); entry(2, 7, 32, 50);
        big32(o, 0);
        big32(o, 0x030000); big32(o, first); big32(o, 0); big32(o, 0);
        big32(o, 0); big32(o, uint32_t(second.size())); big32(o, first ? first - before : 0); big32(o, 0);
        return note(2, std::string("MPF") + '\0', o);
    };
    // Packed once: the index is as long whatever it says, and is put right where it stands.
    const std::vector<uint8_t> blank = index(0);
    std::vector<uint8_t> all = packJpeg(f.picture, 3, quality, { exif, xmp, iso, blank });
    const std::vector<uint8_t> right = index(uint32_t(all.size()));
    const auto stands = std::search(all.begin(), all.end(), blank.begin() + 1, blank.end());
    if (stands == all.end()) throw std::runtime_error("the photo's map has no place");
    std::copy(right.begin() + 1, right.end(), stands);
    all.insert(all.end(), second.begin(), second.end());
    writeWhole(path, all);
}

void writePhoto(const std::string &path, const Finished &f, const Exif &e, int quality)
{
    const std::string end = path.substr(path.find_last_of('.') + 1);
    if (end == "heic" || end == "avif") writeHeif(path, f, e, quality, end == "avif");
    else if (end == "jxl") writeJxl(path, f, e, quality);
    else writeJpeg(path, f, e, quality);
}

namespace {
// Lossless JPEG, the packing DNG readers know (ITU T.81, process 14, predictor 1).
std::vector<uint8_t> lossless(const std::vector<uint16_t> &v, int w, int h, int parts, int bits)
{
    std::array<uint32_t, 17> seen{};
    const auto each = [&](auto &&take) {
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) for (int c = 0; c < parts; c++) {
            const size_t i = (size_t(y) * size_t(w) + size_t(x)) * size_t(parts) + size_t(c);
            const int guess = x ? v[i - size_t(parts)] : y ? v[i - size_t(w) * size_t(parts)] : 1 << (bits - 1);
            const int d = int(v[i]) - guess;
            take(d, d ? 32 - __builtin_clz(unsigned(std::abs(d))) : 0);
        }
    };
    each([&](int, int n) { seen[size_t(n)]++; });
    // Huffman lengths; with 17 symbols no code gets longer than 16.
    std::array<int, 17> length{};
    struct Node { uint64_t n; std::vector<int> in; };
    std::vector<Node> heap;
    for (int i = 0; i < 17; i++) if (seen[size_t(i)]) heap.push_back({ seen[size_t(i)], { i } });
    heap.push_back({ 0, { 17 } });      // no code may be all ones: one that nobody uses takes it
    std::array<int, 18> len{};
    while (heap.size() > 1) {
        std::sort(heap.begin(), heap.end(), [](const Node &a, const Node &b) { return a.n > b.n; });
        Node a = heap.back(); heap.pop_back(); Node &b = heap.back();
        b.n += a.n; b.in.insert(b.in.end(), a.in.begin(), a.in.end());
        for (int i : b.in) len[size_t(i)]++;
    }
    std::vector<int> order;
    for (int i = 0; i < 17; i++) if (seen[size_t(i)]) { order.push_back(i); length[size_t(i)] = std::min(len[size_t(i)], 16); }
    std::stable_sort(order.begin(), order.end(), [&](int a, int b) { return length[size_t(a)] < length[size_t(b)]; });
    std::array<uint32_t, 17> code{};
    uint32_t next = 0; int last = 0;
    std::array<uint8_t, 16> counts{};
    for (int s : order) { const int n = length[size_t(s)]; next <<= (n - last); code[size_t(s)] = next++; last = n; counts[size_t(n - 1)]++; }

    std::vector<uint8_t> o{ 0xff, 0xd8, 0xff, 0xc4, 0, uint8_t(19 + order.size()), 0 };
    o.insert(o.end(), counts.begin(), counts.end());
    for (int s : order) o.push_back(uint8_t(s));
    const uint8_t n = uint8_t(parts);
    for (uint8_t b : { uint8_t(0xff), uint8_t(0xc3), uint8_t(0), uint8_t(8 + 3 * n), uint8_t(bits), uint8_t(h >> 8), uint8_t(h), uint8_t(w >> 8), uint8_t(w), n }) o.push_back(b);
    for (uint8_t c = 1; c <= n; c++) for (uint8_t b : { c, uint8_t(0x11), uint8_t(0) }) o.push_back(b);
    for (uint8_t b : { uint8_t(0xff), uint8_t(0xda), uint8_t(0), uint8_t(6 + 2 * n), n }) o.push_back(b);
    for (uint8_t c = 1; c <= n; c++) { o.push_back(c); o.push_back(0); }
    for (uint8_t b : { 1, 0, 0 }) o.push_back(b);
    uint64_t hold = 0; int held = 0;
    const auto put = [&](uint32_t value, int n) {
        hold = hold << n | value; held += n;
        while (held >= 8) { const uint8_t b = uint8_t(hold >> (held - 8)); o.push_back(b); if (b == 0xff) o.push_back(0); held -= 8; }
    };
    each([&](int d, int n) {
        put(code[size_t(n)], length[size_t(n)]);
        if (n && n < 16) put(uint32_t(d < 0 ? d + (1 << n) - 1 : d), n);
    });
    if (held) put((1u << (8 - held)) - 1, 8 - held);
    o.push_back(0xff); o.push_back(0xd9);
    return o;
}

std::array<double, 9> times(const std::array<double, 9> &a, const std::array<double, 9> &b)
{
    std::array<double, 9> o{};
    for (size_t i = 0; i < 3; i++) for (size_t j = 0; j < 3; j++) for (size_t k = 0; k < 3; k++) o[i * 3 + j] += a[i * 3 + k] * b[k * 3 + j];
    return o;
}
std::array<double, 9> inverse(const std::array<double, 9> &m)
{
    const double d = m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6]) + m[2] * (m[3] * m[7] - m[4] * m[6]);
    if (std::fabs(d) < 1e-12) throw std::runtime_error("the colours can't be written to a DNG");
    return { (m[4] * m[8] - m[5] * m[7]) / d, (m[2] * m[7] - m[1] * m[8]) / d, (m[1] * m[5] - m[2] * m[4]) / d,
             (m[5] * m[6] - m[3] * m[8]) / d, (m[0] * m[8] - m[2] * m[6]) / d, (m[2] * m[3] - m[0] * m[5]) / d,
             (m[3] * m[7] - m[4] * m[6]) / d, (m[1] * m[6] - m[0] * m[7]) / d, (m[0] * m[4] - m[1] * m[3]) / d };
}
}

namespace {
constexpr int kSide = 1024;            // of a tile
constexpr int kBits = 12;
std::string cameraName(const Exif &e) { return (e.lens.make.empty() ? "Rime" : e.lens.make) + " " + (e.lens.model.empty() ? "Camera" : e.lens.model); }

// How much more a place far from the middle needs, by colour.
float shadeAt(const Shading &s, size_t c, float fx, float fy)
{
    if (s.gains.empty()) return 1;
    fx = std::clamp(fx, 0.f, 1.f) * float(s.w - 1); fy = std::clamp(fy, 0.f, 1.f) * float(s.h - 1);
    const int x0 = std::min(int(fx), s.w - 2), y0 = std::min(int(fy), s.h - 2);
    const auto g = [&](int q, int r) { const size_t o = size_t(r * s.w + q) * 4; return c == 0 ? s.gains[o] : c == 2 ? s.gains[o + 3] : (s.gains[o + 1] + s.gains[o + 2]) / 2; };
    const float tx = fx - float(x0), ty = fy - float(y0);
    return (1 - ty) * ((1 - tx) * g(x0, y0) + tx * g(x0 + 1, y0)) + ty * ((1 - tx) * g(x0, y0 + 1) + tx * g(x0 + 1, y0 + 1));
}

// A finished picture stands; in a DNG it has to lie as the raw one does.
Picture lay(const Picture &p, int turned)
{
    if (turned % 360 == 0) return p;
    Picture o; o.w = turned % 180 ? p.h : p.w; o.h = turned % 180 ? p.w : p.h; o.rgb.resize(p.rgb.size());
    for (int y = 0; y < o.h; y++) for (int x = 0; x < o.w; x++) {
        const int sx = turned == 90 ? p.w - 1 - y : turned == 180 ? p.w - 1 - x : y, sy = turned == 90 ? x : turned == 180 ? p.h - 1 - y : p.h - 1 - x;
        std::memcpy(&o.rgb[(size_t(y) * size_t(o.w) + size_t(x)) * 3], &p.rgb[(size_t(sy) * size_t(p.w) + size_t(sx)) * 3], 3);
    }
    return o;
}

// A small finished picture first, which files are shown by, then the raw one inside it, as Adobe lays DNGs out.
void writeRaw(const std::string &path, const Burst &b, const Exif &e, const Picture &standing, Tiff raw, const std::vector<std::vector<uint8_t>> &tiles, double brighter, const std::vector<double> &noise)
{
    const std::array<double, 9> toXyz{ 0.4124564, 0.3575761, 0.1804375, 0.2126729, 0.7151522, 0.0721750, 0.0193339, 0.1191920, 0.9503041 };
    std::array<double, 9> ccm{}, wb{};
    for (size_t i = 0; i < 9; i++) ccm[i] = b.ccm[i];
    for (size_t i = 0; i < 3; i++) wb[i * 4] = b.wb[i];
    const auto colour = inverse(times(toXyz, times(ccm, wb)));
    const Picture small = lay(standing, b.rotate);
    const std::vector<uint8_t> preview = packJpeg(small, 3, 85, {});
    // What of it was framed. An editor shows that, and has the rest.
    const auto &c = b.crop;
    const bool part = c[2] < 0.999 || c[3] < 0.999;
    raw.longs(0x0142, { kSide }); raw.longs(0x0143, { kSide });
    if (part) raw.ratio(0xc7b5, { c[1], c[0], c[1] + c[3], c[0] + c[2] });

    std::vector<uint8_t> head;
    uint32_t inner = 0, sub = 0, data = 0;
    for (int round = 0; round < 3; round++) {
        Tiff t, x, r = raw;
        t.longs(0x00fe, { 1 }); t.longs(0x0100, { uint32_t(small.w) }); t.longs(0x0101, { uint32_t(small.h) });
        t.shorts(0x0102, { 8, 8, 8 }); t.shorts(0x0103, { 7 }); t.shorts(0x0106, { 6 });
        t.text(0x010f, e.lens.make.empty() ? "Rime" : e.lens.make); t.text(0x0110, e.lens.model.empty() ? "Camera" : e.lens.model);
        t.longs(0x0111, { data }); t.shorts(0x0115, { 3 }); t.longs(0x0116, { uint32_t(small.h) }); t.longs(0x0117, { uint32_t(preview.size()) });
        t.shorts(0x011c, { 1 }); t.text(0x0131, "Rime Camera"); t.text(0x0132, clock(e.takenMs, e.zoneMinutes));
        t.longs(0x014a, { sub }); t.shorts(0x0212, { 2, 2 }); t.shorts(0x0213, { 1 });
        t.longs(0x8769, { inner });
        t.bytes(0xc612, 1, { 1, 4, 0, 0 }); t.bytes(0xc613, 1, { 1, 3, 0, 0 });
        t.text(0xc614, cameraName(e));
        t.ratio(0xc621, { colour.begin(), colour.end() }, true);
        t.ratio(0xc628, { 1 / double(b.wb[0]), 1 / double(b.wb[1]), 1 / double(b.wb[2]) });
        t.ratio(0xc62a, { brighter }, true); t.shorts(0xc65a, { 21 });
        t.longs(0xc71a, { 2 });           // the small picture is in sRGB
        { std::vector<uint8_t> v; for (double d : noise) { uint8_t p[8]; std::memcpy(p, &d, 8); v.insert(v.end(), p, p + 8); } auto &n = t.add(0xc761, 12, uint32_t(noise.size())); n.data = v; }
        // Which way up both of them are.
        t.shorts(0x0112, { b.rotate == 90 ? 6u : b.rotate == 180 ? 3u : b.rotate == 270 ? 8u : 1u });
        std::vector<uint32_t> at, size;
        uint32_t o = data + ((uint32_t(preview.size()) + 1) & ~1u);
        for (const auto &tile : tiles) { at.push_back(o); size.push_back(uint32_t(tile.size())); o += uint32_t(tile.size() + 1) & ~1u; }
        r.longs(0x0144, at); r.longs(0x0145, size);
        exposure(x, e);
        const auto outer = t.bake(8);
        sub = 8 + uint32_t(outer.size());
        const auto middle = r.bake(sub);
        inner = sub + uint32_t(middle.size());
        const auto in = x.bake(inner);
        data = inner + uint32_t(in.size());
        head = { 'I', 'I', 42, 0, 8, 0, 0, 0 };
        for (const auto *v : { &outer, &middle, &in }) head.insert(head.end(), v->begin(), v->end());
    }
    Out out(path);
    out.write(head.data(), head.size());
    out.write(preview.data(), preview.size()); if (preview.size() % 2) out.write("", 1);
    for (const auto &tile : tiles) { out.write(tile.data(), tile.size()); if (tile.size() % 2) out.write("", 1); }
    out.done();
}
}

Packed packLight(const Burst &b, const Merged &m)
{
    const int w = m.rgb[0].w, h = m.rgb[0].h;
    // The lens's own shading is taken out, and where the sensor was full a place is white, as in the photo: an editor would
    // make it pink. Both need room above, so everything is written that much darker and the file says so.
    const auto light = [&](int x, int y) {
        std::array<float, 3> v{}, k{};
        for (size_t c = 0; c < 3; c++) { v[c] = std::max(m.rgb[c].at(x, y), 0.f); k[c] = b.wb[c] * shadeAt(b.shading, c, (float(x) + 0.5f) / float(w), (float(y) + 0.5f) / float(h)); }
        const float full = std::max({ v[0], v[1], v[2] }), t = std::clamp((full - 0.86f) / 0.125f, 0.f, 1.f), blind = t * t * (3 - 2 * t);
        for (size_t c = 0; c < 3; c++) v[c] *= k[c];
        if (blind > 0) { const float top = std::max(std::max({ v[0], v[1], v[2] }) * 0.96f, std::min({ k[0], k[1], k[2] })); for (float &c : v) c += blind * (top - c); }
        for (size_t c = 0; c < 3; c++) v[c] /= b.wb[c];
        return v;
    };
    std::atomic<float> top{ 1 };
    parallel(h, [&](int from, int to) {
        float mine = 1;
        for (int y = from; y < to; y++) for (int x = 0; x < w; x++) { const auto v = light(x, y); mine = std::max({ mine, v[0], v[1], v[2] }); }
        for (float was = top; was < mine && !top.compare_exchange_weak(was, mine);) { }
    }, 64);
    const float room = top;

    // Spaced like square roots, this holds all there is above the noise.
    constexpr int steps = 1 << kBits;
    const int across = (w + kSide - 1) / kSide, down = (h + kSide - 1) / kSide;
    std::vector<std::vector<uint8_t>> tiles(size_t(across * down));
    parallel(across * down, [&](int from, int to) {
        for (int t = from; t < to; t++) {
            std::vector<uint16_t> v(size_t(kSide) * kSide * 3);
            for (int y = 0; y < kSide; y++) for (int x = 0; x < kSide; x++) {
                const auto l = light(std::min(t % across * kSide + x, w - 1), std::min(t / across * kSide + y, h - 1));
                for (size_t c = 0; c < 3; c++) v[(size_t(y) * kSide + size_t(x)) * 3 + c] = uint16_t(std::lround(std::sqrt(std::clamp(l[c] / room, 0.f, 1.f)) * (steps - 1)));
            }
            tiles[size_t(t)] = lossless(v, kSide, kSide, 3, kBits);
        }
    }, 1);
    return { w, h, room, std::max(1.f, m.used), std::move(tiles) };
}

void writeDng(const std::string &path, const Burst &b, const Packed &p, const Exif &e, const Picture &small)
{
    constexpr uint32_t steps = 1u << kBits, bits = kBits;
    std::vector<uint32_t> table;
    for (uint32_t i = 0; i < steps; i++) { const double v = double(i) / (steps - 1); table.push_back(uint32_t(std::lround(v * v * 65535))); }
    Tiff r;
    r.longs(0x00fe, { 0 }); r.longs(0x0100, { uint32_t(p.w) }); r.longs(0x0101, { uint32_t(p.h) });
    r.shorts(0x0102, { bits, bits, bits }); r.shorts(0x0103, { 7 }); r.shorts(0x0106, { 34892 }); r.shorts(0x0115, { 3 }); r.shorts(0x011c, { 1 });
    r.shorts(0xc618, table); r.longs(0xc61d, { 65535, 65535, 65535 });
    // Averaged over so many frames, and over neighbours too.
    const double less = 0.42 * 0.42 / double(p.used), k = 1 / double(p.room);
    writeRaw(path, b, e, small, r, p.tiles, std::log2(double(p.room)) + e.lift, { double(b.noise.shot) * less * k, double(b.noise.read) * less * k * k });
}

void writeSensorDng(const std::string &path, const Burst &b, const Frame &f, const Exif &e, const Picture &small)
{
    const int deep = std::max(10, 32 - __builtin_clz(unsigned(b.white)));      // bits
    const int w = b.width & ~1, h = b.height & ~1, across = (w + kSide - 1) / kSide, down = (h + kSide - 1) / kSide;
    std::vector<std::vector<uint8_t>> tiles(size_t(across * down));
    parallel(across * down, [&](int from, int to) {
        for (int t = from; t < to; t++) {
            std::vector<uint16_t> v(size_t(kSide) * kSide);
            for (int y = 0; y < kSide; y++) for (int x = 0; x < kSide; x++) {
                // Past the edge the pattern goes on.
                int sx = t % across * kSide + x, sy = t / across * kSide + y;
                if (sx >= w) sx = w - 2 + (sx & 1);
                if (sy >= h) sy = h - 2 + (sy & 1);
                v[size_t(y) * kSide + size_t(x)] = f.raw.at(sx, sy);
            }
            // Two and two, so that a colour is guessed from its own kind.
            tiles[size_t(t)] = lossless(v, kSide / 2, kSide, 2, deep);
        }
    }, 1);
    Tiff r;
    r.longs(0x00fe, { 0 }); r.longs(0x0100, { uint32_t(w) }); r.longs(0x0101, { uint32_t(h) });
    r.shorts(0x0102, { uint32_t(deep) }); r.shorts(0x0103, { 7 }); r.shorts(0x0106, { 32803 }); r.shorts(0x0115, { 1 }); r.shorts(0x011c, { 1 });
    r.shorts(0x828d, { 2, 2 }); r.bytes(0x828e, 1, { uint8_t(b.cfa[0]), uint8_t(b.cfa[1]), uint8_t(b.cfa[2]), uint8_t(b.cfa[3]) });
    r.bytes(0xc616, 1, { 0, 1, 2 }); r.shorts(0xc617, { 1 });
    r.shorts(0xc619, { 2, 2 }); r.ratio(0xc61a, { double(b.black[0]), double(b.black[1]), double(b.black[2]), double(b.black[3]) }); r.longs(0xc61d, { uint32_t(b.white) });
    if (!b.shading.gains.empty()) {
        // The lens's shading, for the editor to take out: one map for each place of the pattern (DNG's opcode 9, big endian).
        std::vector<uint8_t> o;
        const auto real = [&](double d) { uint64_t u; std::memcpy(&u, &d, 8); big32(o, uint32_t(u >> 32)); big32(o, uint32_t(u)); };
        big32(o, 4);
        for (uint32_t q = 0; q < 4; q++) {
            const Shading &s = b.shading; const uint32_t n = uint32_t(s.w * s.h);
            big32(o, 9); big32(o, 0x01030000); big32(o, 1); big32(o, 76 + n * 4);
            big32(o, q / 2); big32(o, q % 2); big32(o, uint32_t(h)); big32(o, uint32_t(w)); big32(o, 0); big32(o, 1); big32(o, 2); big32(o, 2);
            big32(o, uint32_t(s.h)); big32(o, uint32_t(s.w));
            real(1.0 / (s.h - 1)); real(1.0 / (s.w - 1)); real(0); real(0); big32(o, 1);
            for (uint32_t i = 0; i < n; i++) { const float g = shadeAt(s, size_t(b.cfa[q]), float(i % uint32_t(s.w)) / float(s.w - 1), float(i / uint32_t(s.w)) / float(s.h - 1)); uint32_t u; std::memcpy(&u, &g, 4); big32(o, u); }
        }
        r.bytes(0xc741, 7, o);
    }
    writeRaw(path, b, e, small, r, tiles, e.lift, { double(b.noise.shot), double(b.noise.read) });
}

}
