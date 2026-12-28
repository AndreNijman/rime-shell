import QtQuick
import "../../"
import "../../mobile"

// A button, round at both ends. `strong` is the one thing the page is for, and
// a page has one. Every other is a grey pill, or `outlined` where it stands on
// the page itself or on the coloured block, whose `inks` it then takes as `on`.
// `small` goes at the end of a row. `plain` is only its words or its symbol. It
// gives under the finger and acts on release. When its word changes, the old one
// goes before the button takes its new width.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string label: ""
    property string glyph: ""
    property string name: root.label          // what a screen reader says
    property bool strong: false
    property bool danger: false               // it takes something away: never the lit one
    property bool plain: false
    property bool outlined: false
    property bool small: false
    property var on: null
    property string _word: ""
    onLabelChanged: {
        if (root.visible && !Motion.reduced && root._word !== "" && root.label !== "") return word.restart()
        word.stop(); saying.opacity = 1; root._word = root.label
    }
    Component.onCompleted: root._word = root.label
    SequentialAnimation {
        id: word
        NumberAnimation { target: saying; property: "opacity"; to: 0; duration: Motion.softWordOut }
        ScriptAction { script: { const w = root.implicitWidth; root._word = root.label; widen.from = w - root._wide; widen.restart() } }
        NumberAnimation { target: saying; property: "opacity"; to: 1; duration: Motion.softWordIn }
    }
    // What the width still lacks of its new word's.
    property real _late: 0
    Soft { id: widen; target: root; property: "_late"; to: 0; duration: Motion.softWordIn }
    readonly property bool _lit: root.strong && root.enabled && !root.danger
    property color fill: root.plain || root.outlined ? "transparent" : root._lit ? (root.on ? root.on.on : PhoneLook.pageButton) : root.on ? "transparent" : PhoneLook.pageHigh
    property color ink: root._lit && !root.outlined && !root.plain ? (root.on ? root.on.inkOn : PhoneLook.pageButtonInk) : root.on ? root.on.ink : PhoneLook.pageInk
    readonly property bool _ringed: !root.plain && (root.outlined || root.on !== null && !root._lit)
    readonly property bool pressed: area.pressed && area.containsMouse
    signal tapped()

    readonly property real _wide: root.plain ? row.implicitWidth : root.label === "" ? height : Math.max(root.theme.px(64), row.implicitWidth + 2 * root.theme.px(root.small ? PhoneLook.pad : PhoneLook.section))
    implicitWidth: root._wide + root._late
    height: root.theme.px(root.plain ? 48 : root.small ? 44 : 60)
    opacity: root.enabled ? 1 : 0.5
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.tapped()

    scale: root.pressed && !Motion.reduced ? 0.96 : 1
    Behavior on scale { Soft { duration: root.pressed ? Motion.softPress : Motion.softLift } }

    Rectangle {
        visible: !root.plain
        anchors.fill: parent; radius: height / 2; color: root.fill
        border { width: root._ringed ? 1 : 0; color: root.on ? Qt.alpha(root.on.line, 0.45) : PhoneLook.outline }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: root.ink; opacity: root.pressed ? 0.1 : 0 }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.theme.px(PhoneLook.gap)
        opacity: root.plain && root.pressed ? 0.6 : 1
        Symbol { visible: root.glyph !== ""; anchors.verticalCenter: parent.verticalCenter; glyph: root.glyph; size: root.small ? 20 : 24; color: root.ink }
        Line { id: saying; visible: root._word !== ""; anchors.verticalCenter: parent.verticalCenter; text: root._word; color: root.ink; size: root.small ? PhoneLook.text.small : PhoneLook.text.row; weight: root.small ? 500 : 600; wrapMode: Text.NoWrap }
    }
    MouseArea { id: area; x: root.plain ? -root.theme.px(PhoneLook.edge) : 0; width: parent.width - 2 * x; height: parent.height; onClicked: root.tapped() }
}
