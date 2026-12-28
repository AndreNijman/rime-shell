#!/bin/sh
# phone-panel.sh <output> <quick|calm> [scale]: how often the phone's own panel
# draws, and how large everything is on it.
#
# quick: as often as it can at its present size, for a finger's sake. calm: as
# seldom as it can from 59 Hz up. The panel starts at the rate its driver likes
# best, which is neither. A mode is asked for only where it is another one:
# setting it can blank the panel. With no output named it is the first one.
out="${1:-$(wlr-randr | awk '/^[^ ]/ { print $1; exit }')}"
[ -n "$out" ] || exit 1
rate=$(wlr-randr | awk -v out="$out" -v calm="$2" '
    /^[^ ]/ { mine = $1 == out }
    mine && / px, .* Hz/ {
        hz = $3 + 0; n++; size[n] = $1; at[n] = hz; text[n] = $3
        if (/current/) now = n
    }
    END {
        if (!now) exit
        best = now
        for (i = 1; i <= n; i++)
            if (size[i] == size[now] && at[i] >= 59 && (calm == "calm" ? at[i] < at[best] : at[i] > at[best])) best = i
        if (best != now) print size[best] "@" text[best] "Hz"
    }')
[ -n "$rate$3" ] || exit 0
exec wlr-randr --output "$out" ${3:+--scale "$3"} ${rate:+--mode "$rate"}
