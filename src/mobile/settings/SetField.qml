import QtQuick
import "../../apps/kit"

// One line to type in.
Field {
    id: root
    property string placeholder: ""
    property int hints: Qt.ImhNone
    hint: root.placeholder
    function take() { input.forceActiveFocus() }
    Component.onCompleted: if (root.hints !== Qt.ImhNone) input.inputMethodHints = root.hints
}
