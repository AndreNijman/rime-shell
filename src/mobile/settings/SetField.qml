import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// One line to type in, on a card.
Field {
    id: root
    property string placeholder: ""
    property int hints: Qt.ImhNone
    hint: root.placeholder
    color: PhoneLook.pageHigh
    function take() { input.forceActiveFocus() }
    Component.onCompleted: if (root.hints !== Qt.ImhNone) input.inputMethodHints = root.hints
}
