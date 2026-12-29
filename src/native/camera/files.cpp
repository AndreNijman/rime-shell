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

void writeJpeg(const std::string &path, const Picture &p, const Exif &e, int quality)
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
    static const char head[] = "Exif\0";
    tiff.insert(tiff.begin(), head, head + 6);

    unsigned char *mem = nullptr; unsigned long size = 0;
    jpeg_compress_struct c;
    jpeg_error_mgr err;
    c.err = jpeg_std_error(&err);
    err.error_exit = [](j_common_ptr info) { char s[JMSG_LENGTH_MAX]; info->err->format_message(info, s); throw std::runtime_error(std::string("the photo can't be packed: ") + s); };
    jpeg_create_compress(&c);
    const std::unique_ptr<jpeg_compress_struct, void (*)(jpeg_compress_struct *)> held(&c, [](jpeg_compress_struct *j) { jpeg_destroy_compress(j); });
    jpeg_mem_dest(&c, &mem, &size);
    c.image_width = JDIMENSION(p.w); c.image_height = JDIMENSION(p.h); c.input_components = 3; c.in_color_space = JCS_RGB;
    jpeg_set_defaults(&c);
    jpeg_set_quality(&c, quality, TRUE);
    if (quality >= 90) for (int i = 0; i < 3; i++) c.comp_info[i].h_samp_factor = c.comp_info[i].v_samp_factor = 1;      // colour as sharp as brightness
    c.dct_method = JDCT_ISLOW; c.optimize_coding = TRUE;
    jpeg_start_compress(&c, TRUE);
    jpeg_write_marker(&c, JPEG_APP0 + 1, tiff.data(), unsigned(tiff.size()));
    while (c.next_scanline < c.image_height) {
        JSAMPROW row = const_cast<JSAMPROW>(&p.rgb[size_t(c.next_scanline) * size_t(p.w) * 3]);
        jpeg_write_scanlines(&c, &row, 1);
    }
    jpeg_finish_compress(&c);
    const std::unique_ptr<unsigned char, void (*)(void *)> bytes(mem, std::free);
    Out out(path);
    out.write(mem, size);
    out.done();
}

namespace {
// Lossless JPEG, the packing DNG readers know (ITU T.81, process 14, predictor 1).
std::vector<uint8_t> lossless(const std::vector<uint16_t> &v, int w, int h, int bits)
{
    std::array<uint32_t, 17> seen{};
    const auto each = [&](auto &&take) {
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) for (int c = 0; c < 3; c++) {
            const size_t i = (size_t(y) * size_t(w) + size_t(x)) * 3 + size_t(c);
            const int guess = x ? v[i - 3] : y ? v[i - size_t(w) * 3] : 1 << (bits - 1);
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
    const uint8_t frame[] = { 0xff, 0xc3, 0, 17, uint8_t(bits), uint8_t(h >> 8), uint8_t(h), uint8_t(w >> 8), uint8_t(w), 3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0,
                              0xff, 0xda, 0, 12, 3, 1, 0, 2, 0, 3, 0, 1, 0, 0 };
    o.insert(o.end(), frame, frame + sizeof frame);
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

void writeDng(const std::string &path, const Burst &b, const Merged &m, const Exif &e)
{
    const int w = m.rgb[0].w, h = m.rgb[0].h;
    // Twelve bits spaced like square roots hold all there is above the noise.
    constexpr int bits = 12, steps = 1 << bits;
    std::vector<uint32_t> table;
    for (int i = 0; i < steps; i++) { const double v = double(i) / (steps - 1); table.push_back(uint32_t(std::lround(v * v * 65535))); }

    constexpr int side = 1024;         // in tiles, packed side by side
    const int across = (w + side - 1) / side, down = (h + side - 1) / side;
    std::vector<std::vector<uint8_t>> tiles(size_t(across * down));
    const auto shade = [&](size_t c, int x, int y) {
        const Shading &s = b.shading;
        if (s.gains.empty()) return 1.f;
        const float fx = float(x) / w * float(s.w - 1), fy = float(y) / h * float(s.h - 1);
        const int x0 = std::min(int(fx), s.w - 2), y0 = std::min(int(fy), s.h - 2);
        const auto g = [&](int q, int r) { const size_t o = size_t(r * s.w + q) * 4; return c == 0 ? s.gains[o] : c == 2 ? s.gains[o + 3] : (s.gains[o + 1] + s.gains[o + 2]) / 2; };
        const float tx = fx - x0, ty = fy - y0;
        return (1 - ty) * ((1 - tx) * g(x0, y0) + tx * g(x0 + 1, y0)) + ty * ((1 - tx) * g(x0, y0 + 1) + tx * g(x0 + 1, y0 + 1));
    };
    parallel(across * down, [&](int from, int to) {
        for (int t = from; t < to; t++) {
            std::vector<uint16_t> v(size_t(side) * side * 3);
            for (int y = 0; y < side; y++) for (int x = 0; x < side; x++) {
                const int sx = std::min(t % across * side + x, w - 1), sy = std::min(t / across * side + y, h - 1);
                for (size_t c = 0; c < 3; c++)
                    v[(size_t(y) * side + size_t(x)) * 3 + c] = uint16_t(std::lround(std::sqrt(std::clamp(m.rgb[c].at(sx, sy) * shade(c, sx, sy), 0.f, 1.f)) * (steps - 1)));
            }
            tiles[size_t(t)] = lossless(v, side, side, bits);
        }
    }, 1);

    const std::array<double, 9> toXyz{ 0.4124564, 0.3575761, 0.1804375, 0.2126729, 0.7151522, 0.0721750, 0.0193339, 0.1191920, 0.9503041 };
    std::array<double, 9> ccm{}, wb{};
    for (size_t i = 0; i < 9; i++) ccm[i] = b.ccm[i];
    for (size_t i = 0; i < 3; i++) wb[i * 4] = b.wb[i];
    const auto colour = inverse(times(toXyz, times(ccm, wb)));
    const std::vector<uint32_t> turn{ b.rotate == 90 ? 6u : b.rotate == 180 ? 3u : b.rotate == 270 ? 8u : 1u };

    std::vector<uint8_t> head;
    uint32_t inner = 0, data = 0;
    for (int round = 0; round < 3; round++) {
        Tiff t, x;
        t.longs(0x00fe, { 0 }); t.longs(0x0100, { uint32_t(w) }); t.longs(0x0101, { uint32_t(h) });
        t.shorts(0x0102, { bits, bits, bits }); t.shorts(0x0103, { 7 }); t.shorts(0x0106, { 34892 });
        t.text(0x010f, e.lens.make.empty() ? "Rime" : e.lens.make); t.text(0x0110, e.lens.model.empty() ? "Camera" : e.lens.model);
        t.shorts(0x0112, turn); t.shorts(0x0115, { 3 }); t.shorts(0x011c, { 1 });
        t.text(0x0131, "Rime Camera"); t.text(0x0132, clock(e.takenMs, e.zoneMinutes));
        t.longs(0x0142, { side }); t.longs(0x0143, { side });
        std::vector<uint32_t> at, size;
        uint32_t o = data;
        for (const auto &tile : tiles) { at.push_back(o); size.push_back(uint32_t(tile.size())); o += uint32_t(tile.size() + 1) & ~1u; }
        t.longs(0x0144, at); t.longs(0x0145, size);
        t.longs(0x8769, { inner });
        t.bytes(0xc612, 1, { 1, 4, 0, 0 }); t.bytes(0xc613, 1, { 1, 1, 0, 0 });
        t.text(0xc614, (e.lens.make.empty() ? "Rime" : e.lens.make) + " " + (e.lens.model.empty() ? "Camera" : e.lens.model));
        t.shorts(0xc618, table);
        t.longs(0xc61d, { 65535, 65535, 65535 });
        t.ratio(0xc621, { colour.begin(), colour.end() }, true);
        t.ratio(0xc628, { 1 / b.wb[0], 1 / b.wb[1], 1 / b.wb[2] });
        t.shorts(0xc65a, { 21 });
        exposure(x, e);
        const auto outer = t.bake(8);
        inner = 8 + uint32_t(outer.size());
        const auto in = x.bake(inner);
        data = inner + uint32_t(in.size());
        head = { 'I', 'I', 42, 0, 8, 0, 0, 0 };
        head.insert(head.end(), outer.begin(), outer.end());
        head.insert(head.end(), in.begin(), in.end());
    }
    Out out(path);
    out.write(head.data(), head.size());
    for (const auto &tile : tiles) { out.write(tile.data(), tile.size()); if (tile.size() % 2) out.write("", 1); }
    out.done();
}

}
