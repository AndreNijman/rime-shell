#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-bar-activity-test.sh: what stands beside the clock in the new top bars
#  (tests/bar-activity-test.qml), in Drift, Floe and Thaw.
#
#  Music on the left, the most important other thing on the right with a dot for
#  each of the rest, the volume in the clock's own plate, a notification growing
#  out of it. Looked at on every
#  frame: the group stays centred, the level inside its plate, the time and the
#  level never on top of each other; under Reduce Motion nothing travels, and at
#  rest nothing runs. Then each of these is broken.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
# What is going on comes from the test: no player, phone, update or microphone.
bar_stage() {
    python3 - "$1/src" <<'PY'
import re, sys
for f, names in (("bar/state/BarActivity.qml", {"player": "null", "updating": "false"}),
                 ("services/PushToTalkService.qml", {"micOpen": "false", "indicatorLabel": '""'}),
                 ("services/TouchpadService.qml", {"live": "false", "name": '"Phone"'})):
    p = sys.argv[1] + "/" + f; s = open(p, encoding="utf-8").read()
    for n, v in names.items():
        # The declaration and what it is bound to: up to the next line that is not indented further.
        s, k = re.subn(r"(?m)^    readonly property (\w+) +%s:.*\n(?:     +\S.*\n)*" % n, lambda m: "    property %s %s: %s\n" % (m[1], n, v), s)
        assert k == 1, (f, n, k)
    open(p, "w", encoding="utf-8").write(s)
PY
}
bar_begin bar-activity
bar_shipped 200
mutant "the level comes before its plate" src/bar/BarPlates.qml "_plateUp.value === 1) && root._clock.value >= level.implicitWidth + 2 * root._aside - 12 * root.k" "_plateUp.value === 1)"
mutant "the time stays under the level" src/bar/BarPlates.qml "!root.levelHere && _levelUp.gone && (root.s.solid || !root._plated)" "!root.levelHere"
mutant "text comes before there is room" src/bar/BarPlates.qml " && root._left.value >= root._leftRoom - root._slack" ""
mutant "a plate closes on its text" src/bar/BarPlates.qml "root.rightHere || !_rightUp.gone ?" "root.rightHere ?"
mutant "a plate comes out as a line" src/bar/plates.js "(w - 2 * s.r * k) / (PART * k)" "w / (PART * k)"
mutant "another activity takes the place at once" src/bar/BarDoing.qml "root.up < 0.02 || ticks" "true"
mutant "the group is not centred" src/bar/plates.js "var x0 = mid - (L + clock + R) / 2" "var x0 = mid - (L + clock) / 2"
mutant "the recording is not the most important" src/bar/state/BarActivity.qml 'out.push("update")' 'out.unshift("update")'
mutant "an open microphone waits behind a dot" src/bar/state/BarActivity.qml 'PushToTalkService.micOpen ? "voice"' 'false ? "voice"'
mutant "the bars listen while it is paused" src/bar/BarMusic.qml "root.seen && root.visible && BarActivity.playing" "root.seen && root.visible"
mutant "Reduce Motion is ignored" src/bar/BarPlates.qml 'readonly property SpringFollower _left:  SpringFollower { role: "plate"' 'readonly property SpringFollower _left:  SpringFollower { _p: ({ response: 0.4, damping: 0.9 }); role: "plate"'
mutant "the next message does not wait" src/popups/ToastQueue.qml "root.queue = [...root.queue, n]" "root.startShow(n)"
mutant "a message leaves its window behind" src/bar/BarMessage.qml "open: toast.showing || body.alive" "open: root.bar !== null"
mutant "the date stands out of the plate" src/bar/BarPlates.qml "clock.full || !_dateUp.gone ?" "clock.full ?"
mutant "a plate that leaves changes what it says" src/bar/BarDoing.qml '    function _follow() {
        const id = BarActivity.first
        if (id === "") return
        // A clock, and a percentage with as many digits as before: as wide as it was.
        const ticks = id === root.what && BarActivity.others === root.dots
                      && (root.bold || root.what === "update" && root._shape(root._text(id)) === root._shape(root.text))
        if (root.up < 0.02 || ticks) root._put()
        else if (id !== root.what || BarActivity.others !== root.dots || root._text(id) !== root.text) root.changing = true
    }
    function _shape(text) { return text.replace(/[0-9]/g, "0") }
    function _put() {
        if (BarActivity.first === "") return' '    function _follow() {
        const id = BarActivity.first
        // A clock, and a percentage with as many digits as before: as wide as it was.
        const ticks = id === root.what && BarActivity.others === root.dots
                      && (root.bold || root.what === "update" && root._shape(root._text(id)) === root._shape(root.text))
        if (root.up < 0.02 || ticks) root._put()
        else if (id !== root.what || BarActivity.others !== root.dots || root._text(id) !== root.text) root.changing = true
    }
    function _shape(text) { return text.replace(/[0-9]/g, "0") }
    function _put() {'
mutant "a new one starts with the last one's time" src/bar/BarDoing.qml "root.up < 0.02 || ticks" "ticks"
BAR_QUICK=thaw mutant "what still moves is left on the bare wallpaper" src/bar/BarWindow.qml "Ink.middle(plates.group.x3 - plates.group.x0," "Ink.middle(plates.groupWidth,"
bar_end
