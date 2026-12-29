import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// An outlined circle beside the page's main button.
Rectangle {
    id: root
    property string glyph: ""
    property string text: ""
    property string name: ""
    signal tapped()
    width: Phone.theme.px(60); height: width; radius: width / 2
    color: area.pressed && area.containsMouse ? PhoneLook.pageRaised : PhoneLook.page
    border.width: 1; border.color: PhoneLook.outline
    Accessible.role: Accessible.Button; Accessible.name: root.name; Accessible.onPressAction: root.tapped()
    Symbol { visible: root.glyph !== ""; anchors.centerIn: parent; glyph: root.glyph; size: 22 }
    Line { visible: root.text !== ""; anchors.centerIn: parent; text: root.text; weight: 600 }
    MouseArea { id: area; anchors.fill: parent; onClicked: root.tapped() }
}
