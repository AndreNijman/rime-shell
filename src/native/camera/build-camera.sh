#!/bin/sh
# build-camera.sh <import root> <moc> <rcc> <qsb>: Rime.Camera, for tests and for
# packages that have pkg-config and a C++ compiler (CXX). The shaders are built
# here too, so none can be older than its source.
set -eu
here="$(cd "$(dirname "$0")" && pwd)" out="$1/Rime/Camera" moc="$2" rcc="$3" qsb="$4"
mkdir -p "$out"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
version="$(pkg-config --modversion Qt6Gui)" gui="$(pkg-config --variable=includedir Qt6Gui)/QtGui"
# QRhi, which CameraView draws with, is public but lives among Qt's private headers.
flags="$(pkg-config --cflags Qt6Quick libpipewire-0.3) -I$gui/$version -I$gui/$version/QtGui"
{
    echo '<RCC><qresource prefix="/rime/camera">'
    for s in "$here"/shaders/*.vert "$here"/shaders/*.frag; do
        "$qsb" --glsl "300 es,140,330" -o "$tmp/$(basename "$s").qsb" "$s"
        # A number named like a GLSL function is renamed on the way, and Qt then leaves it 0 without a word.
        if "$qsb" -d "$tmp/$(basename "$s").qsb" | grep -E '^ +(vec[234]|float|mat[34]) _[a-z]+;' >&2; then echo "$s: give that another name" >&2; exit 1; fi
        echo "<file alias=\"$(basename "$s").qsb\">$tmp/$(basename "$s").qsb</file>"
    done
    echo '</qresource></RCC>'
} > "$tmp/shaders.qrc"
"$rcc" --name rimecamerashaders "$tmp/shaders.qrc" -o "$tmp/shaders.cpp"
"$moc" "$here/camera.h" -o "$tmp/moc_camera.cpp" -p "$here"
"$moc" "$here/view.h" -o "$tmp/moc_view.cpp" -p "$here"
# shellcheck disable=SC2046  # pkg-config's answer is words
"$moc" $(pkg-config --cflags-only-I Qt6Quick) "$here/plugin.cpp" -o "$tmp/plugin.moc"
build() {
    # shellcheck disable=SC2086  # the flags are words
    "${CXX:-c++}" -std=c++20 -fPIC -O3 -ffast-math -fno-finite-math-only -Wall -Wextra -Wno-missing-field-initializers -I"$here" -I"$tmp" $flags -c "$1" -o "$tmp/$(basename "$1" .cpp).o"
}
pids=""
for f in plugin camera view live film clock match sound control source-v4l2 source-fake burst look finish encoder; do
    build "$here/$f.cpp" & pids="$pids $!"
done
for f in shaders moc_camera moc_view; do
    build "$tmp/$f.cpp" & pids="$pids $!"
done
for p in $pids; do wait "$p"; done
# shellcheck disable=SC2046
"${CXX:-c++}" -shared -Wl,-z,relro,-z,now -o "$out/librimecamera.so" "$tmp"/*.o $(pkg-config --libs Qt6Quick libpipewire-0.3) -pthread
cp "$here/qmldir" "$out/qmldir"
