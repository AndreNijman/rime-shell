#!/bin/sh
# build-frames.sh <import root> <moc>: Rime.Frames, for tests and for packages
# that have pkg-config and a C++ compiler (CXX).
set -eu
here="$(cd "$(dirname "$0")" && pwd)" out="$1/Rime/Frames"
mkdir -p "$out"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
# shellcheck disable=SC2046  # pkg-config's answer is words
"$2" $(pkg-config --cflags-only-I Qt6Quick) "$here/rime-frames-plugin.cpp" -o "$tmp/rime-frames-plugin.moc"
# shellcheck disable=SC2046
"${CXX:-c++}" -std=c++17 -fPIC -shared -O2 -Wl,-z,relro,-z,now -o "$out/librimeframes.so" \
    "$here/rime-frames-plugin.cpp" -I"$tmp" $(pkg-config --cflags --libs Qt6Quick)
cp "$here/rime-frames-qmldir" "$out/qmldir"
