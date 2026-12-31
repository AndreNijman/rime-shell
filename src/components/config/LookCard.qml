import QtQuick
import "../../"

// The new look's card on its own, for a list where every entry is one (apps,
// computers). A CfgSection with `bare` holds a row of them.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    default property alias content: inner.data
    width: parent ? parent.width : 0
    implicitHeight: inner.implicitHeight + theme.px(10)
    height: implicitHeight
    Rectangle {
        width: parent.width
        height: inner.implicitHeight
        radius: theme.px(14)
        color: SettingsLook.card
    }
    Column {
        id: inner
        x: theme.px(16)
        width: parent.width - 2 * x
    }
}
