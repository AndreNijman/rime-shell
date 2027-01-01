#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-bar-panel-test.sh: the panels of the new top bar, on a private headless
#  labwc (tests/bar-panel-test.qml).
#
#  Every panel in src/bar/panels/*.js is opened and closed in Drift, Floe and
#  Thaw: it comes to rest in the right place and size, inside the output; the
#  keyboard goes in, the arrows move, Escape closes; the white icons stand on
#  the pixels of the ones they copy; a panel closed half way turns round without
#  a jump; closed, nothing is on screen and no clock runs; and the popup of the
#  classic bar does not come up as well. Then each of these is broken.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
BAR_WTYPE="$(command -v wtype)" || { echo "SKIP: wtype is not installed"; exit 0; }
export BAR_WTYPE
bar_begin bar-panel
bar_shipped 46
mutant "the old popup comes up as well" src/popups/PopupLayer.qml "elsewhere: Popups.barPanels.quick !== undefined" ""
mutant "the body stays open" src/bar/BarSlot.qml "            body.open = false
            return" "            return"
mutant "the white icons are off by a pixel" src/bar/BarSlot.qml "x: root.bar.rightX" "x: root.bar.rightX + 1"
mutant "the keyboard stays outside" src/bar/BarSlot.qml "function _focusPanel(p) { if (p && root.def && root.def.keys !== false) (p.focusItem || p).forceActiveFocus() }" "function _focusPanel(p) {}"
mutant "it opens in one jump" src/bar/BarBody.qml "p.response > 0 ?" "p.response > 9 ?"
mutant "the parts' clock never stops" src/bar/BarSlot.qml "c > 0.9 ? 100 : c" "Math.min(c, 1)"
mutant "a layer stays on at rest" src/bar/BarSlot.qml "cut: body.alive && (body.moving || !root.ready)" "cut: body.alive"
mutant "the parts are cut inside the body" src/bar/BarSlot.qml "x: Math.floor(reveal.goes" "x: 10 + Math.floor(reveal.goes"
mutant "a panel that gets shorter is cut off at once" src/bar/BarSlot.qml "Math.max(reveal.now, reveal.most)" "reveal.now"
mutant "the last one's fade is still there on opening" src/bar/BarSlot.qml "body.open || !body.alive ||" "body.open ||"
mutant "an item of the bar does not say what it is" src/bar/BarButton.qml "Accessible.name: root.label" ""
mutant "no shortcut opens a panel" src/state/IpcManager.qml "Popups.barPanel = next" ""
bar_end
