#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-cards-panel-test.sh: the new top bars' desktop menu, shortcuts, window
#  switcher and labwc's workspace view, on a private headless labwc with real
#  pointer and key events (tests/cards-panel-test.qml).
#
#  Where the ALT release that commits the switcher comes from is not covered
#  here: tests/run-window-switcher-test.sh says why.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
BAR_WTYPE="$(command -v wtype)" || { echo "SKIP: wtype is not installed"; exit 0; }
BAR_PYTHON="$(command -v python3)"; BAR_POINTER="$bar_here/lib/vpointer.py"
export BAR_WTYPE BAR_PYTHON BAR_POINTER
bar_begin cards-panel
bar_shipped 28
mutant "logging out does not ask" src/bar/panels/DesktopPanel.qml 'if (action === "logout")' 'if (action === "never")'
mutant "the switcher takes the keyboard" src/bar/panels/cards.js ', keys: false' ''
mutant "the switcher empties as it closes" src/bar/panels/SwitcherPanel.qml "if (root.up) { root.list" "{ root.list"
mutant "Escape closes the shortcuts with a filter in" src/bar/panels/ShortcutsPanel.qml 'event.key === Qt.Key_Escape && filter.text !== ""' 'false'
mutant "windows on labwc are drawn where they may not be" src/bar/panels/OverviewPanel.qml "windows: root.told ? root.windows : []" "windows: CompositorService.windows"
bar_end
