import QtQuick
import "../"
import "../../"
import "../../services"

// The task board, as it is in the classic Dashboard.
PanelPage {
    id: root
    objectName: "dashTasks"
    BarPart {
        width: root.width
        // The height the classic Dashboard gives it, or what the screen has.
        height: Math.min(root.room, root.theme.dashboardHeight - root.theme.px(44))
        KanbanBoard { anchors.fill: parent }
    }
}
