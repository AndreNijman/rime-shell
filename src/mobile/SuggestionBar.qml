import QtQuick
import "../"

// Up to three words for the one being typed. The likeliest is in the middle,
// nearest to both thumbs. It keeps its height with nothing to say: the app
// above would move with every letter otherwise.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    implicitHeight: root.theme.px(44)

    Repeater {
        model: 3
        TouchButton {
            id: cell
            required property int index
            readonly property string says: Suggest.list[[1, 0, 2][index]] ?? ""
            x: index * root.width / 3; width: root.width / 3; height: root.height
            radius: root.theme.px(12)
            enabled: says !== ""; opacity: 1
            name: says
            Accessible.ignored: says === ""
            onTapped: Suggest.pick(says)
            Text {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - root.theme.px(12)); elide: Text.ElideMiddle
                text: cell.says; textFormat: Text.PlainText
                color: cell.index === 1 ? Theme.textPrimary : Theme.textSecondary
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(16); font.weight: cell.index === 1 ? Font.DemiBold : Font.Normal
            }
            Rectangle {
                visible: cell.index > 0 && Suggest.list.length > 1
                anchors.verticalCenter: parent.verticalCenter
                width: 1; height: root.theme.px(20); color: Theme.outlineSoft
            }
        }
    }
}
