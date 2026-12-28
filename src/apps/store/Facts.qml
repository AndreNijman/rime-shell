import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// What is so about an app, a small card for each, in a row that goes on
// sideways. `facts` is [{ label, value, go }]; those without a value are left
// out, and `go` is what a tap does.
Flickable {
    id: root
    property var facts: []
    readonly property ThemeSet theme: Phone.theme
    readonly property var _those: root.facts.filter(f => f.value)
    visible: root._those.length > 0
    height: row.height
    contentWidth: row.width; boundsBehavior: Flickable.StopAtBounds
    leftMargin: root.theme.px(PhoneLook.edge); rightMargin: leftMargin
    Component.onCompleted: contentX = -leftMargin
    Row {
        id: row
        spacing: root.theme.px(8)
        Repeater {
            model: root._those
            Rectangle {
                id: card
                required property var modelData
                readonly property bool leads: modelData.go !== undefined
                width: Math.min(root.theme.px(280), Math.max(name.implicitWidth, value.implicitWidth) + 2 * root.theme.px(18))
                height: words.height + 2 * root.theme.px(13); radius: root.theme.px(PhoneLook.corner.inner)
                color: card.leads && area.pressed ? PhoneLook.pageHigh : PhoneLook.pageRaised
                Accessible.role: card.leads ? Accessible.Link : Accessible.StaticText
                Accessible.name: card.modelData.label + ", " + card.modelData.value
                Accessible.onPressAction: if (card.leads) card.modelData.go()
                Column {
                    id: words
                    x: root.theme.px(18); y: root.theme.px(13); width: parent.width - 2 * x; spacing: root.theme.px(2)
                    Line { id: name; text: card.modelData.label; size: PhoneLook.text.label; color: PhoneLook.pageSecond; wrapMode: Text.NoWrap }
                    Line { id: value; width: parent.width; text: card.modelData.value; wrapMode: Text.NoWrap; elide: Text.ElideRight }
                }
                MouseArea { id: area; anchors.fill: parent; enabled: card.leads; onClicked: card.modelData.go() }
            }
        }
    }
}
