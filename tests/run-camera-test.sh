#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-camera-test.sh: the camera's own parts, without a window. Light, white
#  balance, focus and steadying against made-up sensors (camera-control-test),
#  and a film whose picture and sound must stay together (camera-film-test),
#  made by ffmpeg and by something that behaves like the phone's own encoder.
#
#  Needs a C++ compiler, pkg-config, Qt6Core and ffmpeg.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" src="$(cd "$(dirname "${BASH_SOURCE[0]}")/../src/native/camera" && pwd)"
for t in "${CXX:-c++}" pkg-config ffmpeg; do command -v "$t" >/dev/null || { echo "SKIP: no $t"; exit 0; }; done
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
pass=0; fail=0
# shellcheck disable=SC2046  # pkg-config's answer is words
build() { local out="$1"; shift; (cd "$src" && "${CXX:-c++}" -std=c++20 -O3 -Wall -Wextra -o "$out" "$@" $(pkg-config --cflags --libs Qt6Core) -pthread); }
one() { if "$@"; then pass=$((pass + 1)); else echo "  FAIL  $(basename "$1")"; fail=$((fail + 1)); fi; }
build "$W/control" "$here/camera/camera-control-test.cpp" control.cpp source-fake.cpp burst.cpp & a=$!
build "$W/film" "$here/camera/camera-film-test.cpp" film.cpp encoder.cpp & b=$!
build "$W/match" "$here/camera/camera-match-test.cpp" match.cpp film.cpp encoder.cpp & d=$!
"${CC:-cc}" -shared -fPIC -O2 -Wall -Wextra -U_FORTIFY_SOURCE -o "$W/encoder.so" "$here/camera/encoder-stand-in.c" -ldl & c=$!
wait $a && wait $b && wait $c && wait $d || { echo "FAIL: the tests did not build"; exit 1; }
one "$W/control"
one "$W/film" "$W/film.mp4"
# The click is where it belongs, and the flash is in the same place.
together() { ffmpeg -v error -i "$1" -map 0:a -af aresample=async=1:first_pts=0 -f f32le -ac 2 - | python3 -c '
import array, subprocess, sys
a = array.array("f", sys.stdin.buffer.read()); click = next(i for i, v in enumerate(a[0::2]) if abs(v) > 0.2) / 48000
ask = lambda *w: subprocess.run(w, capture_output=True, check=True).stdout
at = [float(x.split(b",")[0]) for x in ask("ffprobe", "-v", "error", "-select_streams", "v", "-show_entries", "frame=pts_time", "-of", "csv=p=0", sys.argv[1]).split()]
grey = ask("ffmpeg", "-v", "error", "-i", sys.argv[1], "-map", "0:v", "-fps_mode", "passthrough", "-pix_fmt", "gray", "-f", "rawvideo", "-")
flash = at[next(i for i in range(len(at)) if grey[i * 76800 + 500] > 150)]
print("  the click is heard at %.3f s, the flash seen at %.3f s" % (click, flash)); sys.exit(0 if abs(click - 2.021) < 0.012 and abs(flash - click) < 0.034 else 1)' "$1"; }
one together "$W/film.mp4"
# Earbuds that are 230 ms late, which is known only when the film ends: it is moved, and loses nothing.
one "$W/match"
LATE=230 one "$W/film" "$W/late.mp4"; one together "$W/late.mp4"; one test ! -e "$W/late.mp4.part"
steps() { ffmpeg -v error -i "$1" -vf "crop=16:16,format=gray" -fps_mode passthrough -f rawvideo - | python3 -c 'import sys; d = sys.stdin.buffer.read()[::256]; sys.exit(0 if len(d) == 120 and all(b > a for a, b in zip(d, d[1:])) and d[-1] - d[0] > 110 else print(list(d)) or 1)'; }
one "$W/film" slow "$W/slow.mp4"; one steps "$W/slow.mp4"
if [[ "$(ffmpeg -hide_banner -encoders 2>/dev/null)" = *libx265* ]]; then
    phone() { LD_PRELOAD="$W/encoder.so" timeout 60 "$W/film" "$@" > "$1.said" 2>&1 || { tail -5 "$1.said"; return 1; }; }
    pictures() { [ "$(ffprobe -v error -count_frames -select_streams v -show_entries stream=nb_read_frames,color_space:stream_side_data=rotation -of csv=p=0 "$1")" = "bt709,$2,-90" ]; }
    # Each is marked to be turned a quarter clockwise. A film; one shorter than the encoder's own row of pictures; and an encoder that stops answering.
    phone "$W/phone.mp4" phone & a=$!
    (export LATE=-120; phone "$W/phone-late.mp4" phone) & e=$!
    phone "$W/short.mp4" phone 3 & b=$!
    (export STAND_IN_BREAK=quiet; phone "$W/quiet.mp4" phone 60) & c=$!
    one wait $a; one together "$W/phone.mp4"; one wait $e; one together "$W/phone-late.mp4"; one pictures "$W/phone-late.mp4" 128; one wait $b; one pictures "$W/short.mp4" 3; one wait $c
    phone() { LD_PRELOAD="$W/encoder.so" timeout 60 "$W/film" slow "$1" phone; }; one phone "$W/slow-phone.mp4"; one steps "$W/slow-phone.mp4"
else echo "SKIP: this ffmpeg has no x265 to stand in for the phone's encoder"; fi
# What photos are kept as, read by nothing of Rime's.
if command -v python3 >/dev/null; then
    maker="${RIME_PHOTO:-}"; [ -n "$maker" ] || { maker="$W/rime-photo"; "$src/build-photo.sh" "$maker" || exit 1; }
    mkdir "$W/files"; one python3 -I "$here/camera/photo-files.py" "$maker" "$W/files"
else echo "SKIP: no python3"; fi
echo "run-camera-test: passed=$pass failed=$fail"
[ "$fail" = 0 ]
