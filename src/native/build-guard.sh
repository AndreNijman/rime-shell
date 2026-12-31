#!/bin/sh
# build-guard.sh <import root> <moc>: Rime.Guard, for packages and for tests.
# Needs pkg-config and a C++ compiler (CXX). Public Qt headers only.
set -eu
here="$(cd "$(dirname "$0")" && pwd)" out="$1/Rime/Guard"
mkdir -p "$out"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
# shellcheck disable=SC2046  # pkg-config's answer is words
"$2" $(pkg-config --cflags-only-I Qt6Quick Qt6DBus) "$here/rime-guard-plugin.cpp" -o "$tmp/rime-guard-plugin.moc"
# -z defs: a symbol nobody provides fails here, not when the Shell starts.
# shellcheck disable=SC2046
"${CXX:-c++}" -std=c++17 -fPIC -shared -O2 -Wall -Wextra -Wl,-z,relro,-z,now,-z,defs -o "$out/librimeguard.so" \
    "$here/rime-guard-plugin.cpp" -I"$tmp" $(pkg-config --cflags --libs Qt6Quick Qt6DBus)
cp "$here/rime-guard-qmldir" "$out/qmldir"
