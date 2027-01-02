// rime-photo: makes the photo out of a burst the camera wrote down.
//
//     rime-photo develop <burst> --photo <file> [--dng <file>] [--raw <file>] [--scale <1 to 2>] [--quality <n>] [--look <id or .cube>] [--strength <0 to 1>] [--remove]
//         the photo is a .jpg, .heic, .avif or .jxl; --dng keeps all the light of the burst, --raw one frame as the sensor gave it
//     rime-photo formats                  the kinds of photo it can write, as JSON
//     rime-photo show <photo> <jpeg> <n>  one of them as a JPEG of at most n pixels a side
//     rime-photo looks                    the built-in looks, as JSON
//     rime-photo kinds <look>...          what they are like: black and white, warm, cool, faded, vivid, muted
//     rime-photo check <file.cube>        is this a look it can use?
//     rime-photo add <file> <folder>      a .cube, a folder of them or a .zip, into the folder of looks
//
// A process of its own: the camera is ready for the next picture at once, and
// a photo is finished even when the app has been closed.
#include "photo.h"
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sched.h>
#include <stdexcept>
#include <sys/resource.h>

using namespace rime;

// A file from elsewhere may ask for anything.
static void limits()
{
    const rlimit memory{ 3ull << 30, 3ull << 30 }, time{ 60, 60 };
    ::setrlimit(RLIMIT_AS, &memory); ::setrlimit(RLIMIT_CPU, &time);
    setThreads(std::min(threads(), 4));
}

// A phone's fastest cores add a little speed for most of the heat: a photo is made by the others, where there are enough of them.
// RIME_PHOTO_CORES=all takes every one.
static void coolCores()
{
    const char *asked = std::getenv("RIME_PHOTO_CORES");
    if (asked && std::string(asked) == "all") return;
    cpu_set_t may; CPU_ZERO(&may);
    if (::sched_getaffinity(0, sizeof may, &may) != 0) return;
    int size[CPU_SETSIZE] = {}, most = 0;
    for (int i = 0; i < CPU_SETSIZE; i++) if (CPU_ISSET(i, &may)) {
        std::ifstream f("/sys/devices/system/cpu/cpu" + std::to_string(i) + "/cpu_capacity");
        if (!(f >> size[i])) return;
        most = std::max(most, size[i]);
    }
    cpu_set_t cool; CPU_ZERO(&cool);
    for (int i = 0; i < CPU_SETSIZE; i++) if (CPU_ISSET(i, &may) && size[i] < most) CPU_SET(i, &cool);
    const int left = CPU_COUNT(&cool);
    if (left >= 4 && ::sched_setaffinity(0, sizeof cool, &cool) == 0) setThreads(left);
}

int main(int argc, char **argv)
{
    try {
        const std::string what = argc > 1 ? argv[1] : "";
        if (what == "develop") {
            ::setpriority(PRIO_PROCESS, 0, 5);      // the live picture comes first
            coolCores();
            std::printf("%s\n", develop({ argv + 2, argv + argc }).c_str());
            return 0;
        }
        if (what == "looks") {
            std::printf("[");
            bool first = true;
            for (const Look &l : builtinLooks()) { std::printf("%s{\"id\":%s,\"name\":%s}", first ? "" : ",", inJson(l.id).c_str(), inJson(l.name).c_str()); first = false; }
            std::printf("]\n");
            return 0;
        }
        if (what == "kinds") {
            limits();
            static constexpr std::pair<uint32_t, const char *> names[] = { { kMono, "mono" }, { kWarm, "warm" }, { kCool, "cool" }, { kFaded, "faded" }, { kVividKind, "vivid" }, { kMuted, "muted" } };
            for (int i = 2; i < argc; i++) {
                // As it is, and as it comes back from our own way of keeping it.
                const Look l = findLook(argv[i]);
                const uint32_t k = kindsOf(l.cube);
                if (l.cube.n && kindsOf(readCube(packed(l.cube))) != k) throw std::runtime_error("a look changed when it was kept");
                std::string all;
                for (const auto &[bit, name] : names) if (k & bit) all += std::string(" ") + name;
                std::printf("%s%s\n", l.name.empty() ? "look" : l.name.c_str(), all.c_str());
            }
            return 0;
        }
        if (what == "formats") {
            std::string all;
            for (const std::string &s : formats()) all += (all.empty() ? "" : ",") + inJson(s);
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
