import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// A row of the table on an app's page: what it is about, and what is so. One
// that opens something says it in the accent.
Item {
    id: root
    property string label: ""
    property string value: ""
    property string note: ""
    property bool wrong: false          // the value is why something cannot be, or may not go well
    property bool leads: false
    signal tapped()
    visible: root.value !== ""
    implicitHeight: Math.max(Phone.theme.px(52), words.height + Phone.theme.px(28))
    Accessible.role: root.leads ? Accessible.Link : Accessible.StaticText
    Accessible.name: root.label + ", " + root.value + (root.note !== "" ? ", " + root.note : "")
    Accessible.onPressAction: if (root.leads) root.tapped()
    RowGround { pressed: area.pressed && area.containsMouse }
    Line { y: words.y; width: words.x - Phone.theme.px(10); text: root.label; size: PhoneLook.text.entry; quiet: true; weight: 500; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    Column {
        id: words
        x: Phone.theme.px(118); width: parent.width - x; anchors.verticalCenter: parent.verticalCenter; spacing: Phone.theme.px(2)
        Line { width: parent.width; text: root.value; size: PhoneLook.text.entry; color: root.wrong || root.leads ? PhoneLook.appAccent : PhoneLook.pageInk; maximumLineCount: 4; elide: Text.ElideRight }
        Line { width: parent.width; visible: text !== ""; text: root.note; size: PhoneLook.text.detail; quiet: true }
    }
    MouseArea { id: area; anchors.fill: parent; enabled: root.leads; onClicked: root.tapped() }
}
