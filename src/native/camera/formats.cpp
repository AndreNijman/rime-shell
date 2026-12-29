// HEIC, AVIF and JPEG XL: ten bits and more a colour, in less room than a JPEG.
// Each only where its library is there (RIME_HEIF, RIME_JXL; see build-photo.sh).
#include "photo.h"
#include <cstring>
#include <fstream>
#include <iterator>
#include <memory>
#include <stdexcept>
#ifdef RIME_HEIF
#include <libheif/heif.h>
#endif
#ifdef RIME_JXL
#include <jxl/decode_cxx.h>
#include <jxl/encode_cxx.h>
#include <jxl/thread_parallel_runner_cxx.h>
#endif

namespace rime {

namespace {
[[noreturn]] void missing(const std::string &path) { throw std::runtime_error("this Rime can't use the kind of file " + path + " is"); }

#ifdef RIME_HEIF
void need(const heif_error &e, const char *what) { if (e.code != heif_error_Ok) throw std::runtime_error(std::string(what) + ": " + e.message); }
template <class T, void (*Free)(T *)> struct Freed { void operator()(T *p) const { Free(p); } };
struct FreedHandle { void operator()(heif_image_handle *p) const { heif_image_handle_release(p); } };
struct FreedImage { void operator()(heif_image *p) const { heif_image_release(p); } };
using Context = std::unique_ptr<heif_context, Freed<heif_context, heif_context_free>>;
using Handle = std::unique_ptr<heif_image_handle, FreedHandle>;
using Image8 = std::unique_ptr<heif_image, FreedImage>;
#endif
}

std::vector<std::string> formats()
{
    std::vector<std::string> out{ "jpg" };
#ifdef RIME_HEIF
    // The library may have been built without one.
    if (heif_have_encoder_for_format(heif_compression_HEVC)) out.push_back("heic");
    if (heif_have_encoder_for_format(heif_compression_AV1)) out.push_back("avif");
#endif
#ifdef RIME_JXL
    out.push_back("jxl");
#endif
    return out;
}

#ifdef RIME_HEIF
void writeHeif(const std::string &path, const Finished &f, const Exif &e, int quality, bool av1)
{
    const Context context(heif_context_alloc());
    heif_encoder *enc = nullptr;
    need(heif_context_get_encoder_for_format(context.get(), av1 ? heif_compression_AV1 : heif_compression_HEVC, &enc), "the photo can't be packed");
    const std::unique_ptr<heif_encoder, Freed<heif_encoder, heif_encoder_release>> encoder(enc);
    // About what a JPEG of this quality loses, measured on photos: HEVC and AV1 count otherwise.
    need(heif_encoder_set_lossy_quality(enc, std::clamp(av1 ? quality - 7 : quality - 32, 10, 100)), "the photo can't be packed");
    // Not every encoder knows each of these, and it does without. A phone packs these: speed counts.
    // HEVC with all of the colour's detail opens in few programs, and in hardware not at all: that is AVIF's and JPEG XL's part.
    heif_encoder_set_parameter_string(enc, "chroma", av1 ? "444" : "420");
    if (av1) { heif_encoder_set_parameter_integer(enc, "speed", 8); heif_encoder_set_parameter_integer(enc, "threads", std::max(1, threads())); }
    else heif_encoder_set_parameter_string(enc, "preset", "superfast");

    // Neither HEVC nor AV1 takes odd sizes everywhere.
    const int w = f.picture.w & ~1, h = f.picture.h & ~1;
    heif_image *raw = nullptr;
    need(heif_image_create(w, h, heif_colorspace_RGB, heif_chroma_interleaved_RRGGBB_LE, &raw), "the photo can't be packed");
    const Image8 image(raw);
    need(heif_image_add_plane(raw, heif_channel_interleaved, w, h, 10), "there is no memory for the photo");
    size_t stride = 0;
    uint8_t *to = heif_image_get_plane2(raw, heif_channel_interleaved, &stride);
    parallel(h, [&](int from, int until) {
        for (int y = from; y < until; y++) {
            const uint16_t *s = &f.deep[size_t(y) * size_t(f.picture.w) * 3];
            uint8_t *d = to + size_t(y) * stride;
            for (int i = 0; i < w * 3; i++) { const uint32_t v = (uint32_t(s[i]) * 1023 + 32767) / 65535; *d++ = uint8_t(v); *d++ = uint8_t(v >> 8); }
        }
    }, 64);
    const std::unique_ptr<heif_color_profile_nclx, Freed<heif_color_profile_nclx, heif_nclx_color_profile_free>> colour(heif_nclx_color_profile_alloc());
    colour->color_primaries = heif_color_primaries_ITU_R_BT_709_5;
    colour->transfer_characteristics = heif_transfer_characteristic_IEC_61966_2_1;
    colour->matrix_coefficients = heif_matrix_coefficients_ITU_R_BT_601_6;
    colour->full_range_flag = 1;
    need(heif_image_set_nclx_color_profile(raw, colour.get()), "the photo can't be packed");

    heif_image_handle *made = nullptr;
    need(heif_context_encode_image(context.get(), raw, enc, nullptr, &made), "the photo can't be packed");
    const Handle handle(made);
    const std::vector<uint8_t> exif = exifOf(e);
    need(heif_context_add_exif_metadata(context.get(), made, exif.data(), int(exif.size())), "the photo can't be packed");
    std::vector<uint8_t> bytes;
    heif_writer writer{};
    writer.writer_api_version = 1;
    writer.write = [](heif_context *, const void *p, size_t n, void *into) {
        const auto *b = static_cast<const uint8_t *>(p);
        static_cast<std::vector<uint8_t> *>(into)->assign(b, b + n);
        return heif_error{ heif_error_Ok, heif_suberror_Unspecified, "" };
    };
    need(heif_context_write(context.get(), &writer, &bytes), "the photo can't be packed");
    writeWhole(path, bytes);
}
#else
void writeHeif(const std::string &path, const Finished &, const Exif &, int, bool) { missing(path); }
#endif

#ifdef RIME_JXL
void writeJxl(const std::string &path, const Finished &f, const Exif &e, int quality)
{
    const auto need = [](JxlEncoderStatus s) { if (s != JXL_ENC_SUCCESS) throw std::runtime_error("the photo can't be packed"); };
    const auto runner = JxlThreadParallelRunnerMake(nullptr, size_t(std::max(1, threads())));
    const auto enc = JxlEncoderMake(nullptr);
    need(JxlEncoderSetParallelRunner(enc.get(), JxlThreadParallelRunner, runner.get()));
    need(JxlEncoderUseContainer(enc.get(), JXL_TRUE)); need(JxlEncoderUseBoxes(enc.get()));
    JxlBasicInfo info;
    JxlEncoderInitBasicInfo(&info);
    info.xsize = uint32_t(f.picture.w); info.ysize = uint32_t(f.picture.h);
    info.bits_per_sample = 12; info.num_color_channels = 3;
    // Its own way to keep colours is the smaller one, unless nothing may be lost.
    info.uses_original_profile = quality >= 100 ? JXL_TRUE : JXL_FALSE;
    need(JxlEncoderSetBasicInfo(enc.get(), &info));
    JxlColorEncoding colour;
    JxlColorEncodingSetToSRGB(&colour, JXL_FALSE);
    need(JxlEncoderSetColorEncoding(enc.get(), &colour));
    JxlEncoderFrameSettings *set = JxlEncoderFrameSettingsCreate(enc.get(), nullptr);
    need(JxlEncoderFrameSettingsSetOption(set, JXL_ENC_FRAME_SETTING_EFFORT, 4));
    if (quality >= 100) need(JxlEncoderSetFrameLossless(set, JXL_TRUE)); else need(JxlEncoderSetFrameDistance(set, JxlEncoderDistanceFromQuality(float(std::min(quality + 1, 99)))));
    std::vector<uint8_t> exif{ 0, 0, 0, 0 };
    { const auto t = exifOf(e); exif.insert(exif.end(), t.begin(), t.end()); }
    need(JxlEncoderAddBox(enc.get(), "Exif", exif.data(), exif.size(), JXL_FALSE));
    JxlEncoderCloseBoxes(enc.get());
    const JxlPixelFormat how{ 3, JXL_TYPE_UINT16, JXL_LITTLE_ENDIAN, 0 };
    need(JxlEncoderAddImageFrame(set, &how, f.deep.data(), f.deep.size() * 2));
    JxlEncoderCloseInput(enc.get());
    std::vector<uint8_t> bytes(1 << 20);
    uint8_t *next = bytes.data(); size_t room = bytes.size();
    for (;;) {
        const JxlEncoderStatus s = JxlEncoderProcessOutput(enc.get(), &next, &room);
        const size_t have = size_t(next - bytes.data());
        if (s == JXL_ENC_SUCCESS) { bytes.resize(have); break; }
        if (s != JXL_ENC_NEED_MORE_OUTPUT) throw std::runtime_error("the photo can't be packed");
        bytes.resize(bytes.size() * 2); next = bytes.data() + have; room = bytes.size() - have;
    }
    writeWhole(path, bytes);
}
#else
void writeJxl(const std::string &path, const Finished &, const Exif &, int) { missing(path); }
#endif

// For whoever can't show these by themselves. Eight bits are enough for a look at it.
Picture readPhoto(const std::string &path)
{
    std::ifstream in(path, std::ios::binary);
    if (!in) throw std::runtime_error(path + " can't be opened");
    const std::vector<uint8_t> bytes{ std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>() };
    Picture p;
    const auto sized = [&](int w, int h) {
        if (w < 1 || h < 1 || int64_t(w) * h > 200'000'000) throw std::runtime_error(path + " has no usable size");
        p.w = w; p.h = h; p.rgb.resize(size_t(w) * size_t(h) * 3);
    };
#ifdef RIME_JXL
    if (const JxlSignature is = JxlSignatureCheck(bytes.data(), bytes.size()); is == JXL_SIG_CODESTREAM || is == JXL_SIG_CONTAINER) {
        const auto runner = JxlThreadParallelRunnerMake(nullptr, size_t(std::max(1, threads())));
        const auto dec = JxlDecoderMake(nullptr);
        const JxlPixelFormat how{ 3, JXL_TYPE_UINT8, JXL_NATIVE_ENDIAN, 0 };
        if (JxlDecoderSubscribeEvents(dec.get(), JXL_DEC_BASIC_INFO | JXL_DEC_FULL_IMAGE) != JXL_DEC_SUCCESS || JxlDecoderSetParallelRunner(dec.get(), JxlThreadParallelRunner, runner.get()) != JXL_DEC_SUCCESS
            || JxlDecoderSetInput(dec.get(), bytes.data(), bytes.size()) != JXL_DEC_SUCCESS) throw std::runtime_error(path + " can't be read");
        JxlDecoderCloseInput(dec.get());
        for (;;) {
            const JxlDecoderStatus s = JxlDecoderProcessInput(dec.get());
            if (s == JXL_DEC_BASIC_INFO) {
                JxlBasicInfo info;
                if (JxlDecoderGetBasicInfo(dec.get(), &info) != JXL_DEC_SUCCESS) throw std::runtime_error(path + " can't be read");
                sized(int(info.xsize), int(info.ysize));
            } else if (s == JXL_DEC_NEED_IMAGE_OUT_BUFFER) {
                if (JxlDecoderSetImageOutBuffer(dec.get(), &how, p.rgb.data(), p.rgb.size()) != JXL_DEC_SUCCESS) throw std::runtime_error(path + " can't be read");
            } else if (s == JXL_DEC_FULL_IMAGE || s == JXL_DEC_SUCCESS) {
                if (p.rgb.empty()) throw std::runtime_error(path + " can't be read");
                return p;
            } else throw std::runtime_error(path + " can't be read");
        }
    }
#endif
#ifdef RIME_HEIF
    const Context context(heif_context_alloc());
    need(heif_context_read_from_memory_without_copy(context.get(), bytes.data(), bytes.size(), nullptr), path.c_str());
    heif_image_handle *first = nullptr;
    need(heif_context_get_primary_image_handle(context.get(), &first), path.c_str());
    const Handle handle(first);
    heif_image *raw = nullptr;
    need(heif_decode_image(first, &raw, heif_colorspace_RGB, heif_chroma_interleaved_RGB, nullptr), path.c_str());
    const Image8 image(raw);
    sized(heif_image_get_primary_width(raw), heif_image_get_primary_height(raw));
    size_t stride = 0;
    const uint8_t *from = heif_image_get_plane_readonly2(raw, heif_channel_interleaved, &stride);
    if (!from) throw std::runtime_error(path + " can't be read");
    for (int y = 0; y < p.h; y++) std::memcpy(&p.rgb[size_t(y) * size_t(p.w) * 3], from + size_t(y) * stride, size_t(p.w) * 3);
    return p;
#endif
    missing(path);
}

}
