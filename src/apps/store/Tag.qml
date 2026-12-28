import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// A word about an app, beside its name.
Rectangle {
    id: root
    property alias text: word.text
    width: word.width + 2 * Phone.theme.px(8); height: word.height + 2 * Phone.theme.px(3); radius: height / 2
    color: PhoneLook.pageHigh
    Line { id: word; anchors.centerIn: parent; size: PhoneLook.text.caption; strong: true; color: PhoneLook.pageSecond; wrapMode: Text.NoWrap }
}
