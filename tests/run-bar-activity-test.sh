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
bar_shipped 150
mutant "the level runs out over its neighbours" src/bar/BarPlates.qml "        clip: true
        visible: level.opacity > 0" "        visible: level.opacity > 0"
mutant "the time stays under the level" src/bar/BarPlates.qml "Math.max(0, 1 - root._swap / 0.35)" "1 - root._swap * 0.5"
mutant "the group is not centred" src/bar/plates.js "var x0 = mid - (L + clock + R) / 2" "var x0 = mid - (L + clock) / 2"
mutant "the recording is not the most important" src/bar/state/BarActivity.qml 'out.push("update")' 'out.unshift("update")'
mutant "an open microphone waits behind a dot" src/bar/state/BarActivity.qml 'PushToTalkService.micOpen ? "voice"' 'false ? "voice"'
mutant "the bars listen while it is paused" src/bar/BarMusic.qml "root.seen && root.visible && BarActivity.playing" "root.seen && root.visible"
mutant "Reduce Motion is ignored" src/bar/BarPlates.qml 'readonly property SpringFollower _left:  SpringFollower { role: "plate"' 'readonly property SpringFollower _left:  SpringFollower { _p: ({ response: 0.4, damping: 0.9 }); role: "plate"'
mutant "the next message does not wait" src/popups/ToastQueue.qml "root.queue = [...root.queue, n]" "root.startShow(n)"
mutant "a message leaves its window behind" src/bar/BarMessage.qml "open: toast.showing || body.alive" "open: root.bar !== null"
mutant "the date stands out of the plate" src/bar/BarPlates.qml "Math.min(clock._more, face.room)" "clock._more"
mutant "a plate that leaves changes what it says" src/bar/BarDoing.qml "if (BarActivity.doing.includes(root.what)) root.text" "root.text"
mutant "a new one starts with the last one's time" src/bar/BarDoing.qml "function onDoingChanged() { Qt.callLater(root._say) }" "function onDoingChanged() { }"
BAR_QUICK=thaw mutant "what still moves is left on the bare wallpaper" src/bar/BarWindow.qml "Ink.middle(plates.group.x3 - plates.group.x0," "Ink.middle(plates.groupWidth,"
bar_end
