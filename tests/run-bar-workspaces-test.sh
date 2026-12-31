#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-bar-workspaces-test.sh: the new top bar numbers the workspaces as the
#  classic one does. Both strips are given the same list, once as Hyprland
#  makes it (a fixed grid, some of it empty) and once as niri does (what is
#  there, from 1), and must show the same numbers with the same one marked
#  (tests/bar-workspaces-test.qml). Then the new strip is broken.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
# The list comes from the test instead of a compositor.
bar_stage() {
    python3 - "$1/src/services/compositor/CompositorService.qml" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
for old, new in (("readonly property var workspaces: root.backend ? root.backend.workspaces : []", "property var workspaces: []"),
                 ("readonly property int workspaceSlots:\n        root.backend ? root.backend.workspaceSlots : 0", "property int workspaceSlots: 0")):
    assert s.count(old) == 1, old
    s = s.replace(old, new)
open(p, "w").write(s)
PY
}
bar_begin bar-workspaces
bar_shipped 6
mutant "it counts from the list, not the number" src/bar/BarWorkspaces.qml "String(slot.entry.idx !== undefined ? slot.entry.idx : slot.entry.name)" "String(slot.index)"
mutant "an empty one is shown" src/bar/BarWorkspaces.qml "(slot.entry ? slot.entry.occupied : false)" "slot.entry !== null"
bar_end
