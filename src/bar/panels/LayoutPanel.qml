import QtQuick
import "../"
import "../../"
import "../../components"
import "../../modules/Left/layouts.js" as Layouts
import "../icons.js" as Icons

// How windows are placed: every layout as a picture, its name and what it does.
BarPanel {
    id: root
    panelWidth: root.theme.px(320)
    // What fits on a line; a screen reader says the whole of layouts.js.
    readonly property var brief: ({ dwindle: "Each window halves the space", master: "One large, the rest beside it",
                                    monocle: "Fills the screen, Alt+Tab switches", scrolling: "Side by side in a strip" })
    ServiceRef { service: CompositorService.layoutRef; active: root.shown }

    PanelHead { width: root.contentWidth; text: "Window layout" }
    PanelList {
        width: root.contentWidth
        visible: CompositorService.layouts.length > 0
        most: root.maxHeight - root.pad.top - root.pad.bottom - root.theme.px(76)
        Repeater {
            model: CompositorService.layouts
            PanelRow {
                id: row
                required property string modelData
                width: root.contentWidth
                art: Icons.layout(modelData)
                label: Layouts.name(modelData); sub: root.brief[modelData] || Layouts.detail(modelData)
                on: modelData === CompositorService.layoutName
                spoken: label + ". " + Layouts.detail(modelData) + (on ? ", in use" : "")
                onActivated: CompositorService.setLayout(modelData)
                tail: BarIcon {
                    visible: row.on
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    name: "check"; size: root.theme.px(17); color: Theme.textPrimary
                }
            }
        }
    }
    PanelNote {
        width: root.contentWidth
        big: CompositorService.layouts.length === 0
        text: big ? "Windows are not tiled on this desktop" : "Applies to every workspace."
    }
}
