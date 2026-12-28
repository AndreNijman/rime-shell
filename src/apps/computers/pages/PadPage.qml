import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// This phone as the computer's touchpad and keyboard. What the fingers mean
// is worked out by the helper; this hands over where they are.
AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
    property string computer: ""
    readonly property var c: Link.computer(root.computer) || ({ name: "" })
    readonly property var pad: Link.pad || ({ phase: "connecting", armed: [], locked: [], message: "", command: "" })
    readonly property bool ready: root.pad.phase === "ready"
    title: "Touchpad"
    subtitle: root.c.name
    fixed: true
    onShownChanged: {
        if (root.shown) {
            Link.ask("pad_settings", { speed: Prefs.padSpeed, natural: Prefs.padNatural })
            Link.ask("pad_open", { computer: root.computer })
        } else Link.ask("pad_close")
    }
    Component.onDestruction: Link.ask("pad_close")

    readonly property string why: ({
        connecting: "Connecting…", paused: root.c.name + " is locked. Unlock it at its keyboard.", locked: root.c.name + " is locked. Unlock it at its keyboard.",
        unsupported: root.c.name + " can’t be used this way.", lost: "The connection dropped. It comes back by itself.",
        off: "Someone at " + root.c.name + " has to allow this phone first. Run this there:"
    })[root.pad.phase] || root.pad.message || "Not available right now."

    component Hold: TouchButton {
        id: hold
        property string button: "left"
        height: root.theme.px(64); radius: root.theme.px(20)
        fill: PhoneLook.pageRaised
        enabled: root.ready
        onPressedChanged: Link.ask("pad_button", { button: hold.button, down: hold.pressed })
    }
    component Mod: TouchButton {
        id: mod
        property string mod: ""
        property string key: ""
        readonly property bool armed: mod.mod !== "" && root.pad.armed.indexOf(mod.mod) >= 0
        readonly property bool stuck: mod.mod !== "" && root.pad.locked.indexOf(mod.mod) >= 0
        width: (keys.width - 5 * keys.spacing) / 6; height: Phone.touch; radius: root.theme.px(16)
        fill: stuck ? Theme.active : armed ? Theme.surfaceSelected : PhoneLook.group
        ink: stuck ? Theme.onAccent : Theme.textPrimary
        enabled: root.ready
        Line { anchors.centerIn: parent; size: 13; strong: true; text: mod.name; color: mod.ink }
        onTapped: mod.mod !== "" ? Link.ask("pad_mod", { mod: mod.mod }) : Link.ask("pad_key", { key: mod.key })
    }

    middle: [
        Rectangle {
            id: surface
            anchors { top: parent.top; bottom: keys.top; bottomMargin: root.theme.px(10); left: parent.left; right: parent.right; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12) }
            radius: root.theme.px(28); color: PhoneLook.group
            border.width: root.theme.px(2); border.color: root.pad.dragging ? Theme.active : "transparent"
            MultiPointTouchArea {
                anchors.fill: parent
                enabled: root.ready
                mouseEnabled: false
                maximumTouchPoints: 5
                function tell(verb, points) {
                    const u = Phone.theme.scale
                    for (const p of points) Link.ask(verb, { finger: p.pointId, x: p.x / u, y: p.y / u })
                }
                onPressed: points => tell("pad_down", points)
                onUpdated: points => tell("pad_move", points)
                onReleased: points => tell("pad_up", points)
                onCanceled: points => tell("pad_up", points)
            }
            Column {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: root.theme.px(24) }
                spacing: root.theme.px(14)
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰟸"; color: Theme.textTertiary; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(56); opacity: root.ready ? 0.5 : 1 }
                Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; quiet: true; visible: !root.ready; text: root.why }
                Rectangle {
                    visible: root.pad.command !== ""; width: parent.width; height: cmd.height + root.theme.px(24); radius: root.theme.px(14); color: PhoneLook.pageRaised
                    Line { id: cmd; x: root.theme.px(14); y: root.theme.px(12); width: parent.width - 2 * x; mono: true; size: 13; text: root.pad.command; wrapMode: Text.Wrap }
                }
                PillButton { anchors.horizontalCenter: parent.horizontalCenter; visible: !root.ready && ["connecting", "paused", "lost", "unsupported"].indexOf(root.pad.phase) < 0
                             strong: true; label: "Try again"; onTapped: Link.ask("pad_retry") }
            }
        },
        Row {
            id: keys
            anchors { bottom: buttons.top; bottomMargin: root.theme.px(10); left: parent.left; right: parent.right; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12) }
            spacing: root.theme.px(6)
            Mod { name: "Esc"; key: "escape" }
            Mod { name: "Apps"; key: "super" }
            Mod { name: "Super"; mod: "super" }
            Mod { name: "Ctrl"; mod: "ctrl" }
            Mod { name: "Alt"; mod: "alt" }
            Mod { name: "Shift"; mod: "shift" }
        },
        Row {
            id: buttons
            anchors { bottom: parent.bottom; bottomMargin: root.theme.px(10); left: parent.left; right: parent.right; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12) }
            spacing: root.theme.px(8)
            Hold { width: (parent.width - parent.spacing) * 0.6; button: "left"; name: "Left button" }
            Hold { width: (parent.width - parent.spacing) * 0.4; button: "right"; name: "Right button" }
        },
        TextInput {
            id: typing
            width: 1; height: 1; opacity: 0
            cursorDelegate: Item {}         // the usual one blinks, unseen, and draws a frame each time
            inputMethodHints: Qt.ImhLatinOnly | Qt.ImhMultiLine | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            Accessible.name: "Type on the computer"
            onTextChanged: if (text !== "") { const t = text; text = ""; Link.ask("pad_text", { text: t }) }
            Keys.onShortcutOverride: e => { if (!(e.modifiers === Qt.AltModifier && e.key === Qt.Key_Left)) e.accepted = true }
            Keys.onPressed: e => {
                const name = Format.keyName(e.key, Qt), mods = Format.modBits(e.modifiers, Qt)
                const letter = name === "" && (mods & 6) ? Format.keyLetter(e.key, false) : ""
                if (name === "" && letter === "") return
                for (const [bit, mod] of [[4, "ctrl"], [2, "alt"], [1, "shift"]])
                    if ((mods & bit) && root.pad.armed.indexOf(mod) < 0 && root.pad.locked.indexOf(mod) < 0) Link.ask("pad_mod", { mod: mod })
                if (name !== "") Link.ask("pad_key", { key: name })
                else Link.ask("pad_text", { text: letter })
                e.accepted = true
            }
        }
    ]
    bar: [
        PillButton { width: parent.width; label: "Keyboard"; glyph: "󰌌"; enabled: root.ready; onTapped: { typing.forceActiveFocus(); Qt.inputMethod.show() } }
    ]
}
