import QtQuick
import "../"
import "../../"
import "../../services"

// The keyboard layouts that are set up, and the one in use.
BarPanel {
    id: root
    panelWidth: root.theme.px(280)
    PanelHead { width: root.contentWidth; text: "Keyboard" }
    PanelList {
        width: root.contentWidth
        visible: KeyboardLayoutService.available
        most: root.maxHeight - root.pad.top - root.pad.bottom - root.theme.px(42)
        Repeater {
            model: KeyboardLayoutService.available ? KeyboardLayoutService.names.length : 0
            PanelRow {
                id: row
                required property int index
                width: root.contentWidth
                icon: "keyboard"
                label: KeyboardLayoutService.names[index] || KeyboardLayoutService.labels[index] || ""
                sub: KeyboardLayoutService.labels[index] || ""
                on: index === KeyboardLayoutService.index
                spoken: label + (on ? ", in use" : "")
                onActivated: if (!on) KeyboardLayoutService.choose(index)
                tail: BarIcon {
                    visible: row.on
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    name: "check"; size: root.theme.px(17); color: Theme.textPrimary
                }
            }
        }
    }
    PanelNote {
        width: root.contentWidth; big: true
        visible: !KeyboardLayoutService.available
        text: "Only one keyboard layout is set up"
    }
}
