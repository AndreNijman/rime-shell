import QtQuick
import "../"
import "../../"

// "Are you sure?", in place of what was pressed. The answer counts only once
// the question has stood there for a moment with nothing pressed, so a second
// quick click or a held key never says yes.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    property string title: ""
    property string text: ""
    property string yes: ""
    property bool   bad: false
    readonly property bool ready: root._up && !quiet.running     // yes means yes now
    property bool   _up: false
    signal confirmed()
    signal cancelled()

    function begin() {
        root._up = true
        quiet.restart()
        yesButton.itemAt(0).forceActiveFocus(Qt.TabFocusReason)
    }
    function end() { root._up = false; quiet.stop() }

    spacing: root.theme.px(12)
    topPadding: root.theme.px(4); bottomPadding: root.theme.px(4)

    Timer { id: quiet; interval: 500 }
    // A held key repeats; only a fresh press counts.
    Item {
        id: held
        Keys.onPressed: function (event) {
            event.accepted = event.isAutoRepeat && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)
        }
    }

    BarPart {
        width: root.width; height: heading.implicitHeight
        BarText {
            id: heading
            x: root.theme.px(4); width: parent.width - 2 * x
            k: root.theme.scale; text: root.title
            font.pixelSize: root.theme.fs(16); font.weight: Font.Bold
            color: Theme.textPrimary; wrapMode: Text.WordWrap
            Accessible.role: Accessible.Heading; Accessible.name: root.title
        }
    }
    BarPart {
        width: root.width; height: words.implicitHeight
        BarText {
            id: words
            x: root.theme.px(4); width: parent.width - 2 * x
            k: root.theme.scale; text: root.text
            font.weight: Font.Normal; color: Theme.textSecondary; wrapMode: Text.WordWrap
            Accessible.role: Accessible.StaticText; Accessible.name: root.text
        }
    }
    BarPart {
        width: root.width; height: row.height + root.theme.px(4)
        Row {
            id: row
            x: root.theme.px(4); y: root.theme.px(4)
            spacing: root.theme.px(8)
            // A button for each colour: one that changed would fade from blue to red.
            Repeater {
                id: yesButton
                model: [root.bad]
                PanelButton {
                    required property bool modelData
                    objectName: "askYes"
                    implicitHeight: root.theme.px(32)
                    text: root.yes; tone: modelData ? "bad" : "go"
                    Accessible.description: root.title + " " + root.text
                    Keys.forwardTo: [held]
                    onActivated: {
                        if (!root._up) return
                        if (quiet.running) { quiet.restart(); return }
                        root.end()
                        root.confirmed()
                    }
                }
            }
            PanelButton {
                objectName: "askNo"
                implicitHeight: root.theme.px(32)
                text: "Cancel"
                onActivated: root.cancelled()
            }
        }
    }
}
