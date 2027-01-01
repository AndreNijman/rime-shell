#!/bin/sh
# glass-shaders.sh <out.h>: the shaders glass.cpp takes, as text in a header.
set -eu
here="$(cd "$(dirname "$0")" && pwd)/shaders"
{
    echo 'struct GlassShader { const char *name, *text; };'
    echo 'static const GlassShader kGlassShaders[] = {'
    for s in small motion polish hiss quiet rest glass; do printf '{ "%s", R"shader(' "$s"; cat "$here/$s.frag"; echo ')shader" },'; done
    echo '};'
} > "$1"
