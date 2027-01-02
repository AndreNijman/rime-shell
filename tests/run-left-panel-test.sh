#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-left-panel-test.sh: the Rime menu, window layout, open windows, update
#  and keyboard panels of the new top bar, on a private headless labwc
#  (tests/left-panel-test.qml).
#
#  Nothing here can shut anything down: PowerControl.sh is replaced, in a copy
#  of the tree, by a script that writes down what it was asked, and the harness
#  puts refusing stand-ins for systemctl, loginctl and sudo first on PATH. The
#  compositor's list of windows, tiling layouts and keyboard layouts are
#  stand-ins too, since labwc has no such layouts.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
BAR_WTYPE="$(command -v wtype)" || { echo "SKIP: wtype is not installed"; exit 0; }
export BAR_WTYPE

bar_stage() {
    local W="$HEADLESS_W"
    export BAR_RECORD="$W/ran" RIME_UPDATE_STATE="$W/update-state" RIME_LIVE_STATUS="$W/live-status" \
        RIME_UPDATE_PROGRESS="$W/none/progress.json" RIME_UPDATE_REARM_MS=300 RIME_RELEASE_JSON="$W/none.json" RIME_RELEASE_DELAY_MS=600000 \
        RIME_SESSION_HELPER="$W/bin/_stub" RIME_SESSION_DIR="$W/sessions"
    BAR_PENDING="$(cat "$bar_here/fixtures/live-update/pending-reboot.json")"; export BAR_PENDING
    mkdir -p "$RIME_SESSION_DIR"; printf '[Desktop Entry]\nName=Gaming\n' > "$RIME_SESSION_DIR/rime-gaming.desktop"
    : > "$BAR_RECORD"; rm -f "$RIME_UPDATE_STATE" "$RIME_LIVE_STATUS"
    printf '#!/bin/sh\necho "terminal $*" >> "%s"\n' "$BAR_RECORD" > "$W/bin/xdg-terminal-exec"; chmod +x "$W/bin/xdg-terminal-exec"
    printf '#!/bin/sh\necho "busctl $*" >> "%s"\n' "$BAR_RECORD" > "$W/bin/busctl"; chmod +x "$W/bin/busctl"
    cat > "$1/src/scripts/PowerControl.sh" <<'X'
#!/bin/sh
# Writes down what the shell asked for, and does nothing.
[ "$1" = windows-check ] || echo "$1" >> "$BAR_RECORD"
X
    grep -q 'systemctl\|loginctl\|sudo' "$1/src/scripts/PowerControl.sh" && { echo "the real power script is still there"; exit 1; }
    python3 - "$1/src/services/compositor/LabwcBackend.qml" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
def sub(old, new):
    global s
    assert s.count(old) == 1, old
    s = s.replace(old, new)
sub("    readonly property var windows: {", '''    property var said: []
    property var windows: [
        { handle: "a", title: "notes.txt", appId: "org.example.Editor", workspaceId: -1, output: "", focused: true },
        { handle: "b", title: "Inbox", appId: "org.example.Mail", workspaceId: -1, output: "", focused: false },
        { handle: "c", title: "", appId: "org.example.Files", workspaceId: -1, output: "", focused: false }]
    property var keyboardLayouts: ({ labels: ["US", "DE", "GR"], names: ["English (US)", "German", "Greek"], index: 0 })
    function switchKeyboardLayout(to) {
        const k = root.keyboardLayouts, n = k.labels.length
        root.keyboardLayouts = ({ labels: k.labels, names: k.names, index: typeof to === "number" ? to : (k.index + (to === "prev" ? n - 1 : 1)) % n })
    }
    readonly property var _windows: {''')
sub("function focusWindow(handle) {", "function focusWindow(handle) {\n        root.said = root.said.concat(['focus ' + handle])")
sub("function closeWindow(handle) {", "function closeWindow(handle) {\n        root.said = root.said.concat(['close ' + handle]); root.windows = root.windows.filter(w => w.handle !== handle)")
sub("    readonly property var    layouts:           []", '    property var layouts: ["dwindle", "master", "scrolling", "monocle"]')
sub('    readonly property string layoutName:        ""', '    property string layoutName: "dwindle"')
sub("function setLayout(name)                   { /* unreachable: capability is false */ }", "function setLayout(name) { root.layoutName = name }")
sub("tilingLayout:         false", "tilingLayout: true")
sub("keyboardLayouts:     false", "keyboardLayouts: true")
open(p, "w", encoding="utf-8").write(s)
PY
}

bar_begin left-panel
bar_shipped 55
mutant "shutting down does not ask" src/bar/panels/power.js 'action !== "suspend"' 'action !== "suspend" && action !== "shutdown"'
mutant "a second quick click says yes" src/bar/panels/PanelAsk.qml "if (quiet.running) { quiet.restart(); return }" ""
mutant "a held key says yes" src/bar/panels/PanelAsk.qml "event.accepted = event.isAutoRepeat &&" "event.accepted = false &&"
mutant "a layout is stepped to" src/services/KeyboardLayoutService.qml "switchKeyboardLayout(i)" 'switchKeyboardLayout("next")'
mutant "a closed window's row stays" src/bar/panels/WindowsPanel.qml "onFolded: kept.drop(modelData)" ""
bar_end
