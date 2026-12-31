#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-bar-style-test.sh: the choice of top bar (Settings → Appearance → Top
#  bar), driven on a private headless labwc (tests/bar-style-test.qml).
#
#  Classic → Drift → Floe → Thaw → Drift → Classic in one running Shell: the
#  bar, the palette and the frame change with the setting and all come back;
#  each new style at rest is centred, clear of its sides, with targets of at
#  least 32 px and a name on each; the ink follows the wallpaper side by side;
#  every icon opens and closes its panel; focus mode clears it all away.
#  Then each of these is broken on a copy of the tree and must fail.
#
#  Skips cleanly (status 0) without quickshell or a compositor.
#  BAR_STYLE_NO_MUTANTS=1 runs the shipped tree only.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=tests/lib/headless.sh
. "$here/lib/headless.sh"
headless_require quickshell python3
M_ROOT="$(mktemp -d)"
cleanup() { rm -f "$root/.bar-style-test.qml"; rm -rf "$M_ROOT"; headless_cleanup; }
trap cleanup EXIT INT TERM
headless_begin
W="$HEADLESS_W"
headless_start labwc 1920x1080 || exit 0

# A white picture, and one black on the left half: PNGs without a library.
export BS_PICTURES="$W/pictures"; mkdir -p "$BS_PICTURES"
python3 - "$BS_PICTURES" <<'PY'
import struct, sys, zlib
def png(path, row, w=320, h=180):
    def chunk(k, d): return struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress((b"\0" + row) * h)) + chunk(b"IEND", b""))
png(sys.argv[1] + "/white.png", b"\xff" * 960)
png(sys.argv[1] + "/half.png", b"\0" * 480 + b"\xff" * 480)
PY

run_once() {    # run_once TREE, sets PASS FAIL BROKE and leaves the report in $W/out
    local tree="$1" ud="$HOME/.config/rime-shell/src/user_data"
    mkdir -p "$ud"; printf '{"reduceMotion":false}' > "$ud/settings.json"
    headless_rime_palette dark
    cp "$here/bar-style-test.qml" "$tree/.bar-style-test.qml"
    ( cd "$tree" && exec timeout 90 quickshell -p "$tree/.bar-style-test.qml" ) > "$W/qs.log" 2>&1
    rm -f "$tree/.bar-style-test.qml"
    sed -e 's/\x1b\[[0-9;]*m//g' -e 's/^[[:space:]]*WARN qml: //' "$W/qs.log" > "$W/out"
    local s; s="$(grep -o 'bar-style: passed=[0-9]* failed=[0-9]*' "$W/out" | tail -1)"
    PASS=0; FAIL=0; BROKE=0
    if [ -z "$s" ]; then BROKE=1; return; fi
    PASS="${s#*passed=}"; PASS="${PASS%% *}"; FAIL="${s##*failed=}"
    # A binding of the new bar that throws is a failure, whatever it leaves on screen.
    if grep -E "TypeError|ReferenceError|Unable to assign" "$W/out" | grep -E "src/bar/|BarHost"; then FAIL=$((FAIL + 1)); fi
}

echo "== the shipped tree"
run_once "$root"
grep -E "^ *(PASS|FAIL) " "$W/out"
if [ "$BROKE" -ne 0 ] || [ "$FAIL" -ne 0 ] || [ "$PASS" -lt 45 ]; then
    [ "$BROKE" -eq 0 ] || tail -40 "$W/out"
    echo "RESULT: bar-style: passed=$PASS failed=$FAIL broke=$BROKE"; exit 1
fi
shipped=$PASS
[ "${BAR_STYLE_NO_MUTANTS:-0}" = 1 ] && { echo "RESULT: bar-style: passed=$shipped failed=0 (mutants skipped)"; exit 0; }

echo "== mutants (each must fail)"
bad=0
mutant() {      # mutant LABEL FILE OLD NEW
    local M; M="$(mktemp -d "$M_ROOT/m.XXXX")"; cp -r "$root/src" "$M/src"
    python3 - "$M/$2" "$3" "$4" <<'PY' || { echo "  FAIL  '$1' did not apply"; bad=$((bad + 1)); return; }
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1: sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new))
PY
    run_once "$M"
    if [ "$BROKE" -eq 0 ] && [ "$FAIL" -gt 0 ]; then echo "  PASS  '$1' is caught ($FAIL): $(grep -m1 -E '^ *FAIL' "$W/out" | sed 's/^ *FAIL *//')"
    else echo "  FAIL  '$1' survived (broke=$BROKE)"; bad=$((bad + 1)); fi
    rm -rf "$M"
}
mutant "the palette ignores the setting" src/theme/Colors.qml "SettingsService.newBar ? Roles.BLACK : internalLoader" "internalLoader"
mutant "the frame stays" src/windows/Border.qml " && !SettingsService.newBar" ""
mutant "the bar is not swapped" src/bar/BarHost.qml "function onNewBarChanged() { root._pick() }" "function onNewBarChanged() { }"
mutant "the group hangs from the left" src/bar/BarPlates.qml "root.width / 2, root._clock.value" "300 + root._clock.value / 2, root._clock.value"
mutant "one ink for both sides" src/bar/BarWindow.qml "root._ink(ink.inkRight)" "root._ink(ink.inkLeft)"
mutant "the right panel stays with the first bar" src/popups/RightPanel.qml "onAnchorWindowChanged: root._meet()" ""
mutant "focus mode keeps the room" src/bar/BarWindow.qml "root.shown ? root.barHeight : 0" "root.barHeight"
mutant "the line slides without stretching" src/bar/BarWorkspaces.qml 'id: lineR; role: root._onwards ? "markerLead"' 'id: lineR; role: root._onwards ? "markerTrail"'
mutant "small targets" src/bar/BarButton.qml "root.theme.px(32)" "root.theme.px(20)"
[ "$bad" -eq 0 ] || { echo "RESULT: bar-style: $bad mutant(s) not caught"; exit 1; }
echo "RESULT: bar-style: passed=$shipped failed=0, 9 mutants caught"
