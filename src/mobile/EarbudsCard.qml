import QtQuick
import "../"
import "../components"
import "../services/earbuds/earbuds.js" as Buds

// The earbuds in use: what is left in each, and noise control. Put it in any
// column; it takes no room while none are connected here or to another computer
// of yours.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property bool named: true
    readonly property string mode: Earbuds.value("noise") ?? ""
    readonly property bool worn: !Buds.notWorn(Earbuds.state)
    readonly property bool usable: Earbuds.trouble === "" && root.worn
    readonly property var range: Earbuds.state?.caps?.ambient_level ?? null
    visible: Earbuds.shown
    spacing: root.theme.px(10)

    component Words: Text {
        width: root.width; wrapMode: Text.Wrap; textFormat: Text.PlainText
        color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: root.theme.fs(14)
    }

    ServiceRef { service: Earbuds }

    Item {
        width: root.width; height: Phone.touch; visible: root.named
        Words { anchors.verticalCenter: parent.verticalCenter; width: root.width - leave.width - root.theme.px(8); text: Earbuds.name
                color: Theme.textPrimary; font.pixelSize: root.theme.fs(17); font.weight: Font.DemiBold }
        TouchButton {
            id: leave
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            visible: Earbuds.device !== null
            label: "Disconnect"; name: "Disconnect " + Earbuds.name; fill: Theme.surfaceHigh
            onTapped: Earbuds.device.disconnect()
        }
    }
    Words { readonly property string label: text; visible: text !== ""; text: Earbuds.moving ? "Connecting" : Earbuds.elsewhere }
    TouchButton {
        visible: !Earbuds.connected
        enabled: !Earbuds.moving
        label: "Use here"; name: "Use " + Earbuds.name + " here"; fill: Theme.active; ink: Theme.onAccent
        onTapped: Earbuds.useHere()
    }
    Flow {
        visible: Earbuds.connected
        width: root.width; spacing: root.theme.px(14)
        Repeater {
            model: Buds.batteries(Earbuds.state)
            Row {
                id: cell
                required property var modelData
                spacing: root.theme.px(4)
                Accessible.role: Accessible.StaticText
                Accessible.name: modelData.text
                Text { anchors.verticalCenter: parent.verticalCenter; visible: cell.modelData.charging; text: "󰂄"; color: Theme.accentText
                       font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(16) }
                Text { anchors.verticalCenter: parent.verticalCenter; text: cell.modelData.part; color: Theme.textSecondary
                       font.family: Theme.fontUi; font.pixelSize: root.theme.fs(14) }
                Text { anchors.verticalCenter: parent.verticalCenter; text: cell.modelData.level + "%"; color: cell.modelData.low ? Theme.danger : Theme.textPrimary
                       font.family: Theme.fontMono; font.pixelSize: root.theme.fs(15) }
            }
        }
    }

    Row {
        id: modes
        width: root.width; spacing: root.theme.px(6)
        visible: Earbuds.connected && Earbuds.has("noise")
        enabled: root.usable
        Repeater {
            model: [{ value: "nc", label: "Cancel noise" }, { value: "ambient", label: "Ambient" }, { value: "off", label: "Off" }]
            TouchButton {
                id: option
                required property var modelData
                readonly property bool picked: modelData.value === root.mode
                width: (modes.width - 2 * modes.spacing) / 3
                radius: root.theme.px(picked ? 24 : 14)
                label: modelData.label; name: "Noise control: " + modelData.label
                fill: picked ? Theme.active : Theme.surfaceHigh; ink: picked ? Theme.onAccent : Theme.textPrimary
                Accessible.role: Accessible.RadioButton
                Accessible.checked: option.picked
                onTapped: Earbuds.set("noise", modelData.value)
            }
        }
    }
    Column {
        width: root.width; spacing: root.theme.px(6)
        visible: modes.visible && root.mode === "ambient"
        enabled: root.usable
        TouchSlider {
            id: level
            readonly property string label: "Ambient level"
            visible: root.range !== null && Earbuds.value("auto-ambient") !== true
            width: parent.width; name: label; glyph: "󰟅"
            opacity: enabled ? 1 : 0.4
            // Softer than a picked button, which a full bar would look like.
            fill: Qt.tint(Theme.surfaceHigh, Qt.alpha(Theme.active, 0.26)); ink: Theme.textPrimary
            says: visible ? Buds.barToLevel(shown, root.range) : ""
            value: visible ? Buds.levelToBar(Earbuds.value("ambient-level") ?? root.range[0], root.range) : 0
            // Not one change for every pixel: where the finger rests.
            property int put: -1
            onMoved: v => { put = Buds.barToLevel(v, root.range); rest.restart() }
            Timer { id: rest; interval: 150; onTriggered: if (level.put !== Earbuds.value("ambient-level")) Earbuds.set("ambient-level", level.put) }
        }
        Row {
            id: extras
            width: parent.width; spacing: root.theme.px(6)
            Repeater {
                model: [{ setting: "auto-ambient", label: "Adjust by itself" }, { setting: "focus-on-voice", label: "Focus on voices" }]
                    .filter(m => Earbuds.has(m.setting))
                TouchButton {
                    id: extra
                    required property var modelData
                    readonly property bool on: Earbuds.value(modelData.setting) === true
                    width: (extras.width - extras.spacing) / 2
                    radius: root.theme.px(on ? 24 : 14)
                    label: modelData.label
                    fill: on ? Theme.active : Theme.surfaceHigh; ink: on ? Theme.onAccent : Theme.textPrimary
                    Accessible.role: Accessible.CheckBox
                    Accessible.checked: extra.on
                    onTapped: Earbuds.set(modelData.setting, !extra.on)
                }
            }
        }
    }

    Words { visible: text !== ""; color: Theme.danger; text: Earbuds.problem }
    Words { visible: Earbuds.connected && text !== "" && Earbuds.problem === ""; text: Earbuds.trouble !== "" ? Earbuds.trouble : modes.visible && !root.worn ? "Put one in to change noise control" : !modes.visible ? "Reading the earbuds" : "" }
    TouchButton {
        visible: Earbuds.trouble !== ""
        label: Earbuds.state?.disabled ? "Turn on" : "Try again"; fill: Theme.surfaceHigh
        onTapped: Earbuds.retry()
    }
}
