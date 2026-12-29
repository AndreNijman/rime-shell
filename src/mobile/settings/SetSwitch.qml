import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// A row that is on or off. The whole row is the switch.
SetRow {
    id: root
    property bool on: false
    signal toggled()
    onTapped: root.toggled()
    Accessible.role: Accessible.CheckBox
    Accessible.checked: root.on

    Switch { on: root.on }
}
