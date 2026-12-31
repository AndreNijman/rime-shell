import QtQuick
import "../"
import "../components/config"

// A page's title in the new look, and the page's own button beside it.
Item {
    id: root
    property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    property string title:    ""
    property string subtitle: ""
    property Component action: null

    Text {
        id: name
        anchors { left: parent.left; leftMargin: root.theme.px(32); right: act.left; rightMargin: root.theme.px(16)
                  top: parent.top; topMargin: root.theme.px(16) }
        text: root.title
        font.family: Theme.fontUi
        font.pixelSize: root.theme.fs(21)
        font.weight: 650
        color: Theme.textPrimary
        elide: Text.ElideRight
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }
    Text {
        anchors { left: name.left; right: name.right; top: parent.top; topMargin: root.theme.px(45) }
        text: root.subtitle
        font.family: Theme.fontUi
        font.pixelSize: root.theme.fs(13)
        color: SettingsLook.dim
        elide: Text.ElideRight
    }
    Loader {
        id: act
        anchors { right: parent.right; top: parent.top; topMargin: root.theme.px(19) }
        sourceComponent: root.action
    }
}
