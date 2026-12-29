#!/bin/sh
# build-photo.sh <out>: rime-photo, for tests and for packages that have
# pkg-config and a C++ compiler (CXX).
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
# shellcheck disable=SC2046  # pkg-config's answer is words
for f in burst align merge look finish files main; do
    "${CXX:-c++}" -std=c++20 -O3 -ffast-math -fno-finite-math-only -Wall -Wextra -c "$here/$f.cpp" -o "$tmp/$f.o" $(pkg-config --cflags Qt6Core libjpeg) &
    pids="${pids:-} $!"
done
for p in $pids; do wait "$p"; done
# shellcheck disable=SC2046
"${CXX:-c++}" -Wl,-z,relro,-z,now -o "$1" "$tmp"/*.o $(pkg-config --libs Qt6Core libjpeg) -pthread
