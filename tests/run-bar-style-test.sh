#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-bar-style-test.sh: the choice of top bar (Settings → Appearance → Top
#  bar), driven on a private headless labwc (tests/bar-style-test.qml).
#
#  Drift → Classic → Drift → Floe → Thaw → Drift → Classic in one running Shell: the
#  bar, the palette and the frame change with the setting and all come back;
#  each new style at rest is centred, clear of its sides, with targets of at
#  least 32 px and a name on each; the ink follows the wallpaper side by side;
#  every icon opens and closes its panel; focus mode clears it all away.
#  Then each of these is broken on a copy of the tree and must fail.
#
#  Skips cleanly (status 0) without quickshell or a compositor.
#  BAR_NO_MUTANTS=1 runs the shipped tree only.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
bar_begin bar-style

# A white picture, and one black on the left half: PNGs without a library.
export BS_PICTURES="$HEADLESS_W/pictures"; mkdir -p "$BS_PICTURES"
python3 - "$BS_PICTURES" <<'PY'
import struct, sys, zlib
def png(path, row, w=320, h=180):
    def chunk(k, d): return struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress((b"\0" + row) * h)) + chunk(b"IEND", b""))
png(sys.argv[1] + "/white.png", b"\xff" * 960)
png(sys.argv[1] + "/half.png", b"\0" * 480 + b"\xff" * 480)
PY

# With Classic none of src/bar is read: Quickshell reads a folder at the start
# as soon as one file imports it. The settings page's little drawings use the
# shapes alone.
if grep -rnE '^import "[^"]*bar(/state)?"' "$bar_root/shell.qml" "$bar_root/src" --include=*.qml | grep -v "^$bar_root/src/bar/"; then
    echo "RESULT: bar-style: something outside src/bar imports it"; exit 1
fi
for d in src/bar src/bar/panels src/bar/state; do
    for f in "$bar_root/$d"/*.qml; do
        grep -qE "^(singleton )?$(basename "$f" .qml) 1\.0 $(basename "$f")\$" "$bar_root/$d/qmldir" \
            || { echo "RESULT: bar-style: $d/qmldir does not name $(basename "$f")"; exit 1; }
    done
done
bar_shipped 50
mutant "the palette drops internalLoader" src/theme/Colors.qml "readonly property var _p: internalLoader" "readonly property var _p: Roles.BLACK"
mutant "the frame stays" src/windows/Border.qml " && !SettingsService.newBar" ""
mutant "the bar is not swapped" src/windows/BarHost.qml "NotificationService.lastToast = null; root._pick() }" "NotificationService.lastToast = null }"
mutant "the group hangs from the left" src/bar/BarPlates.qml "root.width / 2, root._clock.value" "300 + root._clock.value / 2, root._clock.value"
mutant "one ink for both sides" src/bar/BarWindow.qml "root._ink(ink.inkRight)" "root._ink(ink.inkLeft)"
mutant "the right panel stays with the first bar" src/popups/RightPanel.qml "onAnchorWindowChanged: root._meet()" ""
mutant "focus mode keeps the room" src/bar/BarWindow.qml "root.shown ? Math.max(root.barHeight, root.theme.exclusionGap) : 0" "root.barHeight"
mutant "the line slides without stretching" src/bar/BarWorkspaces.qml 'id: lineR; role: root._onwards ? "markerLead"' 'id: lineR; role: root._onwards ? "markerTrail"'
mutant "small targets" src/bar/BarButton.qml "root.theme.px(32)" "root.theme.px(20)"
bar_end
