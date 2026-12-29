#!/bin/sh
# build-photos.sh <import root> <moc>: Rime.Photos, for tests and for packages that have pkg-config and a C++ compiler (CXX).
set -eu
here="$(cd "$(dirname "$0")" && pwd)" out="$1/Rime/Photos" moc="$2"
mkdir -p "$out"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
flags="$(pkg-config --cflags Qt6Quick)"
"$moc" "$here/library.h" -o "$tmp/moc_library.cpp" -p "$here"
# shellcheck disable=SC2046  # pkg-config's answer is words
"$moc" $(pkg-config --cflags-only-I Qt6Quick) "$here/plugin.cpp" -o "$tmp/plugin.moc"
pids=""
for f in "$here/facts.cpp" "$here/library.cpp" "$here/thumbs.cpp" "$here/plugin.cpp" "$tmp/moc_library.cpp"; do
    # shellcheck disable=SC2086  # the flags are words
    "${CXX:-c++}" -std=c++20 -fPIC -O2 -Wall -Wextra -I"$here" -I"$tmp" $flags -c "$f" -o "$tmp/$(basename "$f" .cpp).o" & pids="$pids $!"
done
for p in $pids; do wait "$p"; done
# shellcheck disable=SC2046
"${CXX:-c++}" -shared -Wl,-z,relro,-z,now -o "$out/librimephotos.so" "$tmp"/*.o $(pkg-config --libs Qt6Quick)
cp "$here/qmldir" "$out/qmldir"
