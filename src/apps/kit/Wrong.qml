import QtQuick
import "../../"
import "../../mobile"

// What was wrong with what was typed, under the field it was typed in. Typing
// again takes it away: `of` is that field.
Line {
    id: root
    property var of: null
    property string why: ""
    function say(text) { root.why = text }
    width: parent ? parent.width : 0
    topPadding: Phone.theme.px(12)
    visible: root.why !== ""
    size: 15; text: root.why; color: PhoneLook.appAccent
    Accessible.role: Accessible.AlertMessage; Accessible.name: root.why
    Connections { target: root.of; function onTextChanged() { if (root.of.text !== "") root.why = "" } }
}
