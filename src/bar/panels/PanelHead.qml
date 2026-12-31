import QtQuick
import "../"
import "../../"

// What a panel or page is, and at its end what works on all of it.
BarPart {
    id: root
    property string text: ""
    default property alias content: tail.data
    implicitHeight: root.theme.px(32)
    height: implicitHeight
    BarText {
        x: root.theme.px(4); height: parent.height
        width: tail.x - x - root.theme.px(8)
        k: root.k; text: root.text
        font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold
        color: Theme.textPrimary; elide: Text.ElideRight
        Accessible.role: Accessible.Heading
        Accessible.name: root.text
    }
    Row {
        id: tail
        anchors { right: parent.right; rightMargin: root.theme.px(4); verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(6)
    }
}
