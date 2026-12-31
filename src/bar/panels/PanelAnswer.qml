import QtQuick
import "../"
import "../../"

// A question under a line, for what cannot be undone.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    property string text: ""
    property string yes: ""
    property string about: ""            // what it is about, for a screen reader
    signal cancelled()
    signal confirmed()
    implicitHeight: root.theme.px(32)
    height: implicitHeight
    onVisibleChanged: if (visible) Qt.callLater(() => { if (root.visible) keep.forceActiveFocus(Qt.TabFocusReason) })
    BarText {
        height: parent.height; width: choices.x - root.theme.px(8)
        k: root.theme.scale; text: root.text; font.weight: Font.Normal; color: Theme.textSecondary; elide: Text.ElideRight
    }
    Row {
        id: choices
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(6)
        PanelButton { id: keep; text: "Cancel"; label: "Keep " + root.about; onActivated: root.cancelled() }
        PanelButton { text: root.yes; label: root.yes + " " + root.about; tone: "bad"; onActivated: root.confirmed() }
    }
}
