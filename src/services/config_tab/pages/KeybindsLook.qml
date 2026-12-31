import QtQuick
import "../../../"
import "../../../theme"
import "../../"
import "../"
import "../../../components"
import "../../../components/config"
import "../../../components/controls"

// Shortcuts in the new look (SettingsLook): the same staged edits as the
// classic list (KeybindsPage, `page`), found by name or by keys, and recorded
// by pressing them.
CfgScroll {
    id: root
    lifecycle: "staged"
    property var page: null
    readonly property string capturing: root.page ? root.page._capturing : ""
    readonly property bool canRecord: CompositorService.can.keyboardInterception
    property string filter: ""
    readonly property var words: root.filter.toLowerCase().replace(/\+/g, " ").split(/\s+/).filter(w => w !== "")
    readonly property var groups: KeybindService.groupedActions
    readonly property int found: root.groups.reduce((n, g) => n + g.actions.filter(a => root.matches(g.name, a)).length, 0)

    readonly property var _caps: ({ "SUPER": "Super", "SHIFT": "Shift", "CTRL": "Ctrl", "ALT": "Alt", "minus": "Minus", "equal": "=",
        "Prior": "Page Up", "Next": "Page Down", "KP_Enter": "Enter", "BackSpace": "Backspace", "bracketleft": "[", "bracketright": "]",
        "backslash": "\\", "semicolon": ";", "apostrophe": "'", "comma": ",", "period": ".", "slash": "/", "grave": "`" })
    function caps(mods, key) {
        if (!key) return []
        const m = String(mods || "").split("+").map(p => p.trim()).filter(p => p !== "")
        return ["CTRL", "SUPER", "ALT", "SHIFT"].filter(k => m.indexOf(k) >= 0)
            .concat(m.filter(k => ["CTRL", "SUPER", "ALT", "SHIFT"].indexOf(k) < 0), [key]).map(k => root._caps[k] || k)
    }
    function bound(action) { return KeybindService.staged[action] || KeybindService.keybinds[action] || { mods: "", key: "" } }
    function called(action) { const b = KeybindService.keybinds[action]; return b ? b.label : action }
    // Every word is the start of a word in the group, the name or the keys. A
    // single letter means that key and nothing else.
    function matches(group, action) {
        if (root.words.length === 0) return true
        const b = root.bound(action)
        const has = (group + " " + root.called(action) + " " + root.caps(b.mods, b.key).join(" ")).toLowerCase().split(/\s+/)
        return root.words.every(w => has.some(h => w.length === 1 ? h === w : h.startsWith(w)))
    }
    // Who has these keys already, or "".
    function holder(action, mods, key) {
        const other = KeybindService.conflictingAction(action, mods, key, KeybindService.staged)
        if (other === "") return KeybindService.wouldConflictHypr(mods, key, KeybindService.staged)
        const g = root.groups.find(g => g.actions.indexOf(other) >= 0)
        return (g ? g.name + ", " : "") + root.called(other)
    }

    CfgSection {
        title: ""
        bare: true
        CfgTextField {
            width: parent.width
            height: theme.px(40)
            art: "search"
            plain: true
            placeholder: "Find a shortcut by name or keys"
            Accessible.name: "Find a shortcut"
            onEdited: function (t) { root.filter = t }
        }
    }
    CfgSection {
        title: ""
        visible: !root.canRecord
        CfgRow {
            art: "info"
            label: "Shortcuts cannot be recorded in this session"
            description: "Edit keybinds.json, RimeShellKeybinds.kdl or rc.xml by hand. You can still remove a shortcut here."
        }
    }
    Text {
        visible: root.words.length > 0 && root.found === 0
        width: parent.width
        topPadding: root.theme.px(28)
        horizontalAlignment: Text.AlignHCenter
        text: "No shortcut matches."
        font.family: Theme.fontUi
        font.pixelSize: root.theme.fs(13.5)
        color: SettingsLook.dim
    }

    Repeater {
        model: root.groups
        delegate: CfgSection {
            id: group
            required property var modelData
            title: group.modelData.name
            visible: group.modelData.actions.some(a => root.matches(group.modelData.name, a))
            Repeater {
                model: group.modelData.actions
                delegate: KeyRow {
                    required property string modelData
                    action: modelData
                    visible: root.matches(group.modelData.name, action)
                }
            }
        }
    }

    component KeyRow: Item {
        id: row
        property string action: ""
        readonly property string label: root.called(row.action)
        readonly property var now: root.bound(row.action)
        readonly property var shipped: KeybindService._defaults[row.action] || null
        readonly property bool staged: KeybindService.staged[row.action] !== undefined
        readonly property bool changed: row.shipped !== null && (row.now.mods !== row.shipped.mods || row.now.key !== row.shipped.key)
        readonly property bool recording: root.capturing !== "" && root.capturing === row.action
        readonly property bool twice: !row.staged && KeybindService.isDuplicate(row.action)
        readonly property var keys: root.caps(row.now.mods, row.now.key)
        property string held: ""
        property string clash: ""
        property int downMods: 0
        property bool down: false

        width: parent ? parent.width : 0
        height: root.theme.px(46)
        function flash() { pulse.restart() }

        function start() {
            if (!root.canRecord || root.capturing !== "" && !row.recording) return
            row.held = ""; row.clash = ""; row.down = false
            KeybindService.loadHyprBinds()
            root.page._capturing = row.action
            catcher.forceActiveFocus()
        }
        function stop(back) {
            if (!row.recording) return
            root.page._capturing = ""
            if (back) combo.forceActiveFocus()
        }
        function reset() {
            const saved = KeybindService.keybinds[row.action]
            if (saved && saved.mods === row.shipped.mods && saved.key === row.shipped.key) KeybindService.unstage(row.action)
            else KeybindService.stage(row.action, row.shipped.mods, row.shipped.key)
        }

        Rectangle { visible: row.y > 1; width: parent.width; height: 1; color: SettingsLook.line }
        Rectangle {
            id: glow
            anchors { fill: parent; margins: 3; leftMargin: -root.theme.px(13); rightMargin: -root.theme.px(13) }
            radius: root.theme.px(11)
            color: SettingsLook.accent
            opacity: 0
            visible: opacity > 0
            SequentialAnimation {
                id: pulse
                NumberAnimation { target: glow; property: "opacity"; from: 0; to: 0.2; duration: SettingsLook.glowIn }
                PauseAnimation  { duration: SettingsLook.glowHold }
                NumberAnimation { target: glow; property: "opacity"; to: 0; duration: SettingsLook.glowOut }
            }
        }
        Column {
            anchors { left: parent.left; right: tools.left; rightMargin: root.theme.px(16); verticalCenter: parent.verticalCenter }
            Text {
                width: parent.width
                text: row.label
                elide: Text.ElideRight
                font.family: Theme.fontUi
                font.pixelSize: root.theme.fs(13.5)
                font.weight: Font.Medium
                color: Theme.textPrimary
            }
            Text {
                visible: row.twice
                width: parent.width
                text: "Also used by " + KeybindService.conflictsWith(row.action)
                elide: Text.ElideRight
                font.family: Theme.fontUi
                font.pixelSize: root.theme.fs(12)
                color: Theme.danger
            }
        }

        // Takes every key while recording. The focus is here and not on the
        // button, so that Return and Space can be recorded too.
        Item {
            id: catcher
            onActiveFocusChanged: if (!activeFocus) row.stop(false)
            Keys.onShortcutOverride: event => { event.accepted = row.recording }
            Keys.onPressed: function (event) {
                event.accepted = true
                if (root.page._isMod(event.key)) {
                    row.clash = ""
                    row.held = root.page._mods(event.modifiers)
                    return
                }
                if (event.isAutoRepeat) return
                row.clash = ""
                row.downMods = event.modifiers
                row.down = true
            }
            // On release, so that the keys do not go on to the window below.
            Keys.onReleased: function (event) {
                event.accepted = true
                if (root.page._isMod(event.key)) {
                    if (row.clash === "") row.held = root.page._mods(event.modifiers)
                    return
                }
                if (event.isAutoRepeat || !row.down) return
                row.down = false
                if (event.key === Qt.Key_Escape && row.downMods === Qt.NoModifier) { row.stop(true); return }
                const k = root.page._keyName(event.key)
                if (k === "") return
                const m = root.page._mods(row.downMods), by = root.holder(row.action, m, k)
                if (by !== "") {
                    row.clash = root.caps(m, k).join(" ") + ": used by " + by
                    return
                }
                KeybindService.stage(row.action, m, k)
                row.stop(true)
            }
        }

        Row {
            id: tools
            anchors { right: parent.right; rightMargin: -root.theme.px(9); verticalCenter: parent.verticalCenter }
            spacing: root.theme.px(8)

            CfgButton {
                art: "undo"
                hint: "Back to the default: " + row.label
                ghost: true
                readonly property bool offered: row.changed && !row.recording
                opacity: offered ? 1 : 0
                enabled: offered
                activeFocusOnTab: offered
                Accessible.ignored: !offered
                anchors.verticalCenter: parent.verticalCenter
                onClicked: { row.reset(); combo.forceActiveFocus() }
                Behavior on opacity { MotionFade {} }
            }
            RimePressable {
                id: combo
                anchors.verticalCenter: parent.verticalCenter
                height: root.theme.px(34)
                width: (row.recording ? says.implicitWidth + root.theme.px(26) : keyCaps.implicitWidth + root.theme.px(10))
                radius: root.theme.px(10)
                interactive: root.canRecord
                activeFocusOnTab: true
                Accessible.name: row.recording
                    ? (row.clash !== "" ? row.clash + ". Press other keys, or Escape" : "Press the new keys, or Escape")
                    : row.label + ", " + (row.keys.length > 0 ? row.keys.join(" ") : "not set") + ". Change"
                onActivated: if (row.recording) row.stop(true); else row.start()
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    readonly property string tone: row.clash !== "" ? "bad" : "blue"
                    color: row.recording ? SettingsLook.wash(tone)
                         : combo.hovered && root.canRecord ? SettingsLook.button : "transparent"
                    Behavior on color { MotionColor {} }
                }
                Text {
                    id: says
                    visible: row.recording
                    anchors.centerIn: parent
                    text: row.clash !== "" ? row.clash
                        : row.held !== "" ? row.held.split(" + ").map(k => root._caps[k] || k).join(" ") + " …" : "Press the new keys"
                    font.family: Theme.fontUi
                    font.pixelSize: root.theme.fs(13)
                    font.weight: Font.DemiBold
                    color: row.clash !== "" ? Theme.danger : SettingsLook.accent
                }
                Row {
                    id: keyCaps
                    visible: !row.recording
                    anchors.centerIn: parent
                    spacing: root.theme.px(4)
                    Text {
                        visible: row.keys.length === 0
                        text: "Not set"
                        font.family: Theme.fontUi
                        font.pixelSize: root.theme.fs(13)
                        color: row.staged ? Theme.warning : SettingsLook.low
                    }
                    Repeater {
                        model: row.keys
                        delegate: Rectangle {
                            id: cap
                            required property string modelData
                            height: root.theme.px(24)
                            width: Math.max(height, letter.implicitWidth + root.theme.px(14))
                            radius: root.theme.px(6)
                            color: row.staged ? SettingsLook.wash("warn") : SettingsLook.button
                            Text {
                                id: letter
                                anchors.centerIn: parent
                                text: cap.modelData
                                font.family: Theme.fontUi
                                font.pixelSize: root.theme.fs(11.5)
                                font.weight: Font.DemiBold
                                color: row.staged ? Theme.warning : Theme.textPrimary
                            }
                        }
                    }
                }
                RimeFocusRing { target: combo }
            }
            CfgButton {
                art: "x"
                hint: "Remove: " + row.label
                ghost: true
                readonly property bool offered: row.keys.length > 0 && !row.recording
                opacity: offered ? 1 : 0
                enabled: offered
                activeFocusOnTab: offered
                Accessible.ignored: !offered
                anchors.verticalCenter: parent.verticalCenter
                onClicked: { KeybindService.stage(row.action, "", ""); combo.forceActiveFocus() }
                Behavior on opacity { MotionFade {} }
            }
        }
    }
}
