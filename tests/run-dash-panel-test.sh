#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-dash-panel-test.sh: the dashboard of the new top bars, on a private
#  headless labwc (tests/dash-panel-test.qml).
#
#  Every page opens by the name its shortcut uses, at one width. On every frame
#  the clock, the cover and the title are where one thing travelling between the
#  bar and the dashboard would be. The search has the keys at once, an app keeps
#  its tile while one types, Enter starts it. The timer goes on without a view.
#  Closed, nothing runs. Then each of these is broken.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
BAR_WTYPE="$(command -v wtype)" || { echo "SKIP: wtype is not installed"; exit 0; }
export BAR_WTYPE
# What plays comes from the test.
bar_stage() {
    python3 - "$1/src" <<'PY'
import re, sys
def put(f, pairs):
    p = sys.argv[1] + "/" + f; s = open(p, encoding="utf-8").read()
    for a, b, n in pairs:
        s, k = re.subn(a, lambda m: b, s); assert k == n, (f, a, k)
    open(p, "w", encoding="utf-8").write(s)
p = sys.argv[1] + "/state/ClockState.qml"; s = open(p, encoding="utf-8").read()
if "testPlayers" not in s:
    s, k = re.subn(r"(?m)^(\w+) \{\n", lambda m: m[0] + "    property var testPlayers: []\n", s, count=1); assert k == 1
    open(p, "w", encoding="utf-8").write(s)
    put("bar/state/BarActivity.qml", [(r"(?m)^    readonly property var  player:.*$", "    property var player: null", 1)])
    put("services/home/PlayerSource.qml", [(r"Mpris\.players\.values", "ClockState.testPlayers", 2), (r'import "\.\./players\.js"', 'import "../../"\nimport "../players.js"', 1)])
PY
}
bar_begin dash-panel
apps="$HOME/.local/share/applications"; mkdir -p "$apps"
for n in Calculator Calendar Camera Chess Clocks Contacts Draw Files Notes Zebra; do
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=sh -c "echo %s >> %s/started"\n' "$n" "$n" "$HOME" > "$apps/dash-$n.desktop"
done
export BAR_STARTED="$HOME/started"
bar_shipped 60
mutant "the clock jumps instead of travelling" src/bar/panels/DashFlyer.qml "readonly property real t: root._there ? root.panel.away : 1" "readonly property real t: 1"
mutant "the title fades with the rest" src/bar/panels/DashPanel.qml 'opacity: root.page === "home" ? 1 : root.fade' "opacity: root.fade"
mutant "in Thaw it is there twice" src/bar/panels/DashPanel.qml "Math.min(go.value, root._cover)" "go.value"
mutant "the plate is empty while it opens" src/bar/BarSlot.qml "body.open || !body.alive || root.panel" "body.open || root.panel"
mutant "every step of a search is shown" src/bar/panels/DashAppsPage.qml "Qt.callLater(root._take)" "root._take()"
mutant "the page of the shortcut is not opened" src/bar/panels/DashPanel.qml "? Popups.dashboardPage : \"home\"" "? \"home\" : \"home\""
mutant "tiles are made anew at every letter" src/bar/panels/DashAppsPage.qml "model: ScriptModel { values: root.rows.filter(r => r.kind === \"app\").map(r => Search.rowId(r)) }" "model: root.rows.filter(r => r.kind === \"app\").map(r => Search.rowId(r))"
mutant "the search does not take the keys" src/bar/panels/DashAppsPage.qml "onWantsKeys: find.input.forceActiveFocus(Qt.OtherFocusReason)" "onWantsKeys: root.forceActiveFocus()"
mutant "the player counts on while nobody looks" src/services/home/PlayerSource.qml "running: root.live && root.isPlaying;" "running: root.isPlaying;"
bar_end
