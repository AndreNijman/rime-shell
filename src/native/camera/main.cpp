// rime-photo: makes the photo out of a burst the camera wrote down.
//
//     rime-photo develop <burst> --photo <file> [--dng <file>] [--raw <file>] [--scale <1 to 2>] [--quality <n>] [--look <id or .cube>] [--strength <0 to 1>] [--remove]
//         the photo is a .jpg, .heic, .avif or .jxl; --dng keeps all the light of the burst, --raw one frame as the sensor gave it
//     rime-photo formats                  the kinds of photo it can write, as JSON
//     rime-photo show <photo> <jpeg> <n>  one of them as a JPEG of at most n pixels a side
//     rime-photo looks                    the built-in looks, as JSON
//     rime-photo check <file.cube>        is this a look it can use?
//     rime-photo add <file> <folder>      a .cube, a folder of them or a .zip, into the folder of looks
//
// A process of its own: the camera is ready for the next picture at once, and
// a photo is finished even when the app has been closed.
#include "photo.h"
#include <chrono>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <stdexcept>
#include <sys/resource.h>

using namespace rime;

static std::string json(const std::string &s)
{
    std::string o = "\"";
    for (char c : s) { if (c == '"' || c == '\\') { o += '\\'; o += c; } else if (static_cast<unsigned char>(c) < 32) o += ' '; else o += c; }
    return o + "\"";
}

// A file from elsewhere may ask for anything.
static void limits()
{
    const rlimit memory{ 3ull << 30, 3ull << 30 }, time{ 60, 60 };
    ::setrlimit(RLIMIT_AS, &memory); ::setrlimit(RLIMIT_CPU, &time);
    setThreads(std::min(threads(), 4));
}

static int develop(int argc, char **argv)
{
    std::string dir, jpeg, dng, raw, look; bool haveLook = false, remove = false;
    float strength = -1, scale = 1; int quality = 94;
    for (int i = 0; i < argc; i++) {
        const std::string a = argv[i];
        const auto value = [&] { if (++i >= argc) throw std::runtime_error(a + " needs a value"); return std::string(argv[i]); };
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
    ::setpriority(PRIO_PROCESS, 0, 5);      // the live picture comes first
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
    {
        const Finished f = finish(b, m, l, !plain, plain);
        e.w = f.picture.w; e.h = f.picture.h;
        tone = f.tone;
        e.lift = std::log2(std::max(double(tone.gain), 0.01));
        if (!jpeg.empty()) writePhoto(jpeg, f, e, quality);
        if (!dng.empty() || !raw.empty()) small = shrink(f.picture, 1600);
    }
    if (!dng.empty()) writeDng(dng, b, light, e, small);
    if (!raw.empty()) { Frame one = ref; readFrame(b, one); writeSensorDng(raw, b, one, e, small); }
    std::printf("{\"jpeg\":%s,\"width\":%d,\"height\":%d,\"frames\":%zu,\"used\":%.2f,\"reference\":%d,\"noise\":[%.3g,%.3g],\"gain\":%.2f,\"lift\":%.2f,\"merge_s\":%.2f,\"total_s\":%.2f}\n",
                json(jpeg).c_str(), e.w, e.h, b.frames.size(), double(m.used), m.reference, double(m.noise.shot), double(m.noise.read), double(tone.gain), double(tone.lift), merged, since());
    if (remove) std::filesystem::remove_all(dir);
    return 0;
}

int main(int argc, char **argv)
{
    try {
        const std::string what = argc > 1 ? argv[1] : "";
        if (what == "develop") return develop(argc - 2, argv + 2);
        if (what == "looks") {
            std::printf("[");
            bool first = true;
            for (const Look &l : builtinLooks()) { std::printf("%s{\"id\":%s,\"name\":%s}", first ? "" : ",", json(l.id).c_str(), json(l.name).c_str()); first = false; }
            std::printf("]\n");
            return 0;
        }
        if (what == "formats") {
            std::string all;
            for (const std::string &s : formats()) all += (all.empty() ? "" : ",") + json(s);
            std::printf("[%s]\n", all.c_str());
            return 0;
        }
        if (what == "show" && argc == 5) {
            limits();
            writeWhole(argv[3], packJpeg(shrink(readPhoto(argv[2]), std::clamp(std::stoi(argv[4]), 16, 8192)), 3, 88, {}));
            return 0;
        }
        if (what == "check" && argc == 3) { std::printf("{\"size\":%d}\n", openCube(argv[2]).n); return 0; }
        if (what == "add" && argc == 4) { std::printf("%s\n", addLooks(argv[2], argv[3]).c_str()); return 0; }
        std::fprintf(stderr, "rime-photo develop <burst> --photo <file> [--dng <file>] [--raw <file>] | formats | show <photo> <jpeg> <n> | looks | check <file.cube> | add <file> <folder>\n");
        return 2;
    } catch (const std::exception &e) {
        std::fprintf(stderr, "rime-photo: %s\n", e.what());
        return 1;
    }
}
