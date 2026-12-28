import QtQuick
import "../../"
import "../../mobile"

// A row that is on or off. The whole row is the switch.
Row2 {
    id: root
    property bool on: false
    opens: false
    Accessible.role: Accessible.CheckBox
    Accessible.checked: root.on
    ending: Switch { on: root.on; anchors.verticalCenter: parent ? parent.verticalCenter : undefined }
}
