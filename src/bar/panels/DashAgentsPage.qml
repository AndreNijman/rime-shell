import QtQuick
import "../"
import "../../"
import "../../services"

// The agents, once they are switched on in Settings (DashPanel's tabs).
PanelPage {
    id: root
    objectName: "dashAgents"
    BarPart {
        width: root.width
        // The height the classic Dashboard gives it, or what the screen has.
        height: Math.min(root.room, root.theme.dashboardHeight - root.theme.px(44))
        AgentCenter { anchors.fill: parent; onScreen: root.looking }
    }
}
