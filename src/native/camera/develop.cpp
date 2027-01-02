// One burst to the files that were asked for: everything else here, in order.
#include "photo.h"
#include <chrono>
#include <cstdio>
#include <filesystem>
#include <stdexcept>

namespace rime {

std::string inJson(const std::string &s)
{
    std::string o = "\"";
    for (char c : s) { if (c == '"' || c == '\\') { o += '\\'; o += c; } else if (static_cast<unsigned char>(c) < 32) o += ' '; else o += c; }
    return o + "\"";
}

std::string develop(const std::vector<std::string> &args)
{
    std::string dir, jpeg, dng, raw, look; bool haveLook = false, remove = false;
    float strength = -1, scale = 1; int quality = 94;
    for (size_t i = 0; i < args.size(); i++) {
        const std::string &a = args[i];
        const auto value = [&] { if (++i >= args.size()) throw std::runtime_error(a + " needs a value"); return args[i]; };
        if (a == "--photo" || a == "--jpeg") jpeg = value();
        else if (a == "--dng") dng = value();
        else if (a == "--raw") raw = value();
        else if (a == "--scale") scale = std::clamp(std::stof(value()), 0.5f, 2.f);
        else if (a == "--quality") quality = std::clamp(std::stoi(value()), 50, 100);
        else if (a == "--look") { look = value(); haveLook = true; }
        else if (a == "--strength") strength = std::clamp(std::stof(value()), 0.f, 1.f);
        else if (a == "--threads") setThreads(std::clamp(std::stoi(value()), 1, 64));
        else if (a == "--remove") remove = true;
        else if (a.rfind("--", 0) == 0 || !dir.empty()) throw std::runtime_error("unknown option " + a);
        else dir = a;
    }
    if (dir.empty() || (jpeg.empty() && dng.empty() && raw.empty())) throw std::runtime_error("a burst and a file to write are needed");
    const auto start = std::chrono::steady_clock::now();
    const auto since = [&] { return std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count(); };
    Burst b = readBurst(dir);
    if (haveLook) b.look = look;
    if (strength >= 0) b.strength = strength;
    const Look l = findLook(b.look);
    Merged m = merge(b, scale);
    const double merged = since();
    const Frame &ref = b.frames[size_t(m.reference)];
    Exif e;
    e.lens = b.lens; e.exposureUs = ref.exposureUs; e.iso = ref.gain * b.lens.baseIso; e.ev = b.ev;
    e.zoom = 1 / std::max(b.crop[2], b.crop[3]);
    e.takenMs = b.takenMs; e.zoneMinutes = b.zoneMinutes; e.night = ref.exposureUs > 60000;
    Packed light;
    if (!dng.empty()) light = packLight(b, m);
    const std::string end = jpeg.substr(jpeg.find_last_of('.') + 1);
    const bool plain = end != "heic" && end != "avif" && end != "jxl";
    Tone tone;
    Picture small;
    double finished = 0;
    {
        const Finished f = finish(b, m, l, !plain, plain);
        finished = since();
        e.w = f.picture.w; e.h = f.picture.h;
        tone = f.tone;
        e.lift = std::log2(std::max(double(tone.gain), 0.01));
        if (!jpeg.empty()) writePhoto(jpeg, f, e, quality);
        if (!dng.empty() || !raw.empty()) small = shrink(f.picture, 1600);
    }
    if (!dng.empty()) writeDng(dng, b, light, e, small);
    if (!raw.empty()) { Frame one = ref; readFrame(b, one); writeSensorDng(raw, b, one, e, small); }
    char said[2048];
    std::snprintf(said, sizeof said, "{\"jpeg\":%s,\"width\":%d,\"height\":%d,\"frames\":%zu,\"used\":%.2f,\"reference\":%d,\"noise\":[%.3g,%.3g],\"gain\":%.2f,\"lift\":%.2f,\"merge_s\":%.2f,\"finish_s\":%.2f,\"threads\":%d,\"total_s\":%.2f}",
                inJson(jpeg).c_str(), e.w, e.h, b.frames.size(), double(m.used), m.reference, double(m.noise.shot), double(m.noise.read), double(tone.gain), double(tone.lift), merged, finished - merged, threads(), since());
    if (remove) std::filesystem::remove_all(dir);
    return said;
}

}
