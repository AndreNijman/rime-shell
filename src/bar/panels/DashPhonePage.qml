import QtQuick
import "../"
import "../../"
import "../../services"

// The paired phone and computers, as in the classic Dashboard.
PanelPage {
    id: root
    objectName: "dashPhone"
    BarPart {
        width: root.width
        // The height the classic Dashboard gives it, or what the screen has.
        height: Math.min(root.room, root.theme.dashboardHeight - root.theme.px(44))
        PhonePage { anchors.fill: parent; onScreen: root.looking }
    }
}
