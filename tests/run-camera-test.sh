#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-camera-test.sh: the camera's own parts, without a window. Light, white
#  balance, focus and steadying against made-up sensors (camera-control-test),
#  and a film whose picture and sound must stay together (camera-film-test).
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
build "$W/film" "$here/camera/camera-film-test.cpp" film.cpp & b=$!
wait $a && wait $b || { echo "FAIL: the tests did not build"; exit 1; }
one "$W/control"
one "$W/film" "$W/film.mp4"
sound() { ffmpeg -v error -i "$W/film.mp4" -map 0:a -f f32le -ac 2 - | python3 -c '
import array, sys
a = array.array("f", sys.stdin.buffer.read()); at = next(i for i, v in enumerate(a[0::2]) if abs(v) > 0.2) / 48000
print("  the click is heard at %.3f s" % at); sys.exit(0 if abs(at - 2.021) < 0.034 else 1)'; }
one sound
echo "run-camera-test: passed=$pass failed=$fail"
[ "$fail" = 0 ]
