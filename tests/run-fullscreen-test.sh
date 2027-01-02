#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-fullscreen-test.sh — a fullscreen window keeps its screen.
#
#  shell.qml under a headless labwc with two outputs, a fullscreen window of one
#  flat colour on the first, and what is on that screen read back with grim:
#
#    * the bar and the frame are off it, and stay off when another window on the
#      other screen takes the focus (they came back: only the focused window
#      was asked whether it is fullscreen). labwc draws a fullscreen window over
#      the bar by itself, Hyprland does not, so what the Shell decided
#      (ShellState.fullscreenCovers) is read as well as the pixels;
#    * the other screen keeps its bar throughout;
#    * a notification over it is one solid shape from the screen's edge down
#      (it kept a hole where the bar's notch would be);
#    * the bar comes back when the fullscreen window closes.
#
#  Skips (status 0) without quickshell, labwc, grim, notify-send or python3.
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc grim notify-send python3

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

headless_begin; headless_unstub notify-send
export WLR_HEADLESS_OUTPUTS=2
pids=()
staged="$root/.fullscreen-probe.qml"
cleanup() { rm -f "$staged"; [ "${#pids[@]}" -gt 0 ] && kill "${pids[@]}" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM
headless_start labwc || { echo "FAIL: the headless compositor did not start"; exit 1; }
mkdir -p "$HOME/.config/rime-shell/src/user_data" "$HOME/.cache/rime-shell"
printf '{"reduceMotion":true}' > "$HOME/.config/rime-shell/src/user_data/settings.json"
headless_rime_palette dark
log="$HEADLESS_W/shell.log"
quickshell -p "$root/shell.qml" > "$log" 2>&1 & pids+=($!)
for _ in $(seq 1 120); do grep -q "Configuration Loaded" "$log" && break; sleep 0.25; done
grep -q "Configuration Loaded" "$log" || { echo "FAIL: the shell did not load"; tail -20 "$log"; exit 1; }
sleep 2

# A window filling one screen in magenta; and a plain one.
cat > "$HEADLESS_W/window.qml" <<'QML'
import Quickshell
import QtQuick
FloatingWindow {
    visible: true; implicitWidth: 400; implicitHeight: 300
    fullscreen: Quickshell.env("FULL") === "1"
    title: Quickshell.env("FULL") === "1" ? "film" : "other"
    color: Quickshell.env("FULL") === "1" ? "#ff00ff" : "#00ff00"
}
QML
names="$(cat > "$HEADLESS_W/names.qml" <<'QML'
import Quickshell
import QtQuick
ShellRoot { Timer { interval: 300; running: true; onTriggered: { console.log("screens=" + Quickshell.screens.slice().sort((a, b) => a.x - b.x).map(s => s.name + ":" + (s.x + s.width / 2)).join(",") + "," + Math.max(...Quickshell.screens.map(s => s.x + s.width)) + "," + Quickshell.screens[0].height); Qt.quit() } } }
QML
timeout 10 quickshell -p "$HEADLESS_W/names.qml" 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -o 'screens=.*' | cut -d= -f2)"
IFS=, read -r one two width height <<<"$names"
at_one="${one#*:}"; at_two="${two#*:}"; one="${one%:*}"; two="${two%:*}"
[ -n "$two" ] && [ -n "$height" ] || { echo "FAIL: two outputs were asked for, got '$names'"; exit 1; }
# labwc opens a window on the screen the pointer is on.
point() { python3 "$here/lib/vpointer.py" "$width" "$height" move "${1%.*}" $((height / 2)) wait 100 move $((${1%.*} + 3)) $((height / 2)) wait 200 >/dev/null 2>&1; }

# What the Shell decides, from the start (it follows the focus): a line per change.
cat > "$staged" <<'QML'
import Quickshell
import QtQuick
import "src"
import "src/popups"
import "src/nexus"
import "src/windows"
ShellRoot {
    readonly property string covered: Quickshell.screens.map(s => s.name).filter(n => ShellState.fullscreenCovers(n)).join(" ")
    onCoveredChanged: console.log("covered=[" + covered + "]")
}
QML
quickshell -p "$staged" >"$HEADLESS_W/probe.log" 2>&1 & pids+=($!)
sleep 2
covered() { grep -o 'covered=\[.*\]' "$HEADLESS_W/probe.log" | tail -1; }

# look <output> <what>: frame = "clear" if all four edges are the film's colour;
# toast = "whole" if the middle column is covered from the very top down to a
# depth, then film, and the shape is as wide as a notification about that column; bar = "bar" if the top left corner is not film.
look() {
    grim -t ppm -o "$1" "$HEADLESS_W/shot.ppm" && python3 -I - "$HEADLESS_W/shot.ppm" "$2" <<'PY'
import sys
b = open(sys.argv[1], "rb").read()
_, dim, _, px = b.split(b"\n", 3)
w, h = map(int, dim.split())
film = lambda x, y: px[(y*w+x)*3] > 200 and px[(y*w+x)*3+1] < 60 and px[(y*w+x)*3+2] > 200
if sys.argv[2] == "frame":
    n = sum(not film(x, y) for x in range(0, w, 3) for y in (0, 3, 20, h-2)) \
      + sum(not film(x, y) for y in range(0, h, 3) for x in (1, w-2))
    print("clear" if n == 0 else f"{n} samples covered")
elif sys.argv[2] == "toast":
    col = [film(w//2, y) for y in range(h)]
    depth = col.index(True) if True in col else h
    row = [x for x in range(w) if not film(x, 30)]
    placed = bool(row) and len(row) > 250 and abs(row[0] + row[-1] + 1 - w) <= 2 and row[-1] - row[0] + 1 == len(row)
    print("whole" if 40 < depth < h // 2 and all(col[depth:]) and placed else
          f"{len(row)} px wide from {row[0] if row else 0}, covered from the top for {depth} px, {sum(not c for c in col)} px covered in all")
PY
}

[ "$(look "$one" frame)" != clear ] && ok "with nothing fullscreen the bar is there (the control)" || bad "no bar to begin with"
point "$at_one"
FULL=1 quickshell -p "$HEADLESS_W/window.qml" >"$HEADLESS_W/film.log" 2>&1 & film=$!; pids+=("$film")
sleep 3
r="$(look "$one" frame)"
[ "$r" = clear ] && ok "a fullscreen window has its whole screen" || bad "the fullscreen screen is not clear: $r"
[ "$(covered)" = "covered=[$one]" ] && ok "…and the Shell takes the bar off that screen alone" || bad "the Shell says $(covered), not [$one]"

point "$at_two"
FULL=0 quickshell -p "$HEADLESS_W/window.qml" >"$HEADLESS_W/other.log" 2>&1 & other=$!; pids+=("$other")
sleep 3
active="$(cat > "$HEADLESS_W/active.qml" <<'QML'
import Quickshell
import Quickshell.Wayland
import QtQuick
ShellRoot { readonly property var list: ToplevelManager.toplevels.values   // the list starts on first use
    Timer { interval: 1200; running: true; onTriggered: { const t = ToplevelManager.activeToplevel; console.log("active=" + (t ? t.title + "@" + t.screens.map(s => s.name) : "none")); Qt.quit() } } }
QML
timeout 10 quickshell -p "$HEADLESS_W/active.qml" 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -o 'active=.*' | cut -d= -f2)"
[ "$active" = "other@$two" ] && ok "the focus is on the other screen (the setup)" || bad "the focus is on '$active', not other@$two"
r="$(look "$one" frame)"
[ "$r" = clear ] && ok "…and the fullscreen screen is still clear" || bad "the focus left and the bars came back: $r"
[ "$(covered)" = "covered=[$one]" ] && ok "…by the Shell's own doing" || bad "the focus left and the Shell put the bar back: $(covered)"
[ "$(look "$two" frame)" != clear ] && ok "the other screen has its bar" || bad "the other screen lost its bar"

notify-send -t 8000 "A notification" "over a fullscreen window"; sleep 2
r="$(look "$one" toast)"
[ "$r" = whole ] && ok "a notification over it is one solid shape from the screen's edge" || bad "the notification: $r"

kill "$film"; wait "$film" 2>/dev/null; sleep 1.5
[ "$(look "$one" frame)" != clear ] && ok "the bar is back when the fullscreen window closes" || bad "the bar did not come back"

errs="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E 'ReferenceError|TypeError|Unable to assign|is not a function' || true)"
[ -z "$errs" ] && ok "no script error in the shell's log" || bad "script errors: $(head -3 <<<"$errs" | tr '\n' '|')"
echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && echo "RESULT: a fullscreen window keeps its screen" || echo "RESULT: something draws over a fullscreen window"
[ "$fail" -eq 0 ]
