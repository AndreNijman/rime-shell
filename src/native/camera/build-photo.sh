#!/bin/sh
# build-photo.sh <out>: rime-photo, for tests and for packages that have
# pkg-config and a C++ compiler (CXX).
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
version="$(pkg-config --modversion Qt6Core)" core="$(pkg-config --variable=includedir Qt6Core)/QtCore"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
# shellcheck disable=SC2046  # pkg-config's answer is words
# HEIC, AVIF and JPEG XL, where their libraries are.
more="" libs="libjpeg"
if pkg-config --exists libheif; then more="$more -DRIME_HEIF"; libs="$libs libheif"; fi
if pkg-config --exists libjxl libjxl_threads; then more="$more -DRIME_JXL"; libs="$libs libjxl libjxl_threads"; fi
for f in burst develop align merge look pack finish files formats main; do
    # shellcheck disable=SC2086  # the flags are words
    "${CXX:-c++}" -std=c++20 -O3 -ffast-math -fno-finite-math-only -Wall -Wextra -c "$here/$f.cpp" -o "$tmp/$f.o" $more $(pkg-config --cflags Qt6Core $libs) -I"$core/$version" -I"$core/$version/QtCore" &
    pids="${pids:-} $!"
done
for p in $pids; do wait "$p"; done
# shellcheck disable=SC2046,SC2086
"${CXX:-c++}" -Wl,-z,relro,-z,now -o "$1" "$tmp"/*.o $(pkg-config --libs Qt6Core $libs) -pthread
