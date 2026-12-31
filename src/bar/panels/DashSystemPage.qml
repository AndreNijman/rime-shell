import QtQuick
import "../"
import "../../"
import "../../modules/Center"
import "../../services/home"

// This computer: who is at it and since when, then the classic Dashboard's
// readings.
PanelPage {
    id: root
    objectName: "dashSystem"
    BarPart {
        width: root.width; height: root.theme.px(96)
        Avatar { id: avatar }
        ProfileCard { anchors.fill: parent; avatarPath: avatar.path }
    }
    BarPart {
        width: root.width
        height: Math.min(root.room - root.theme.px(96) - root.gap, root.theme.dashboardHeight - root.theme.px(44))
        DashStats { anchors { fill: parent; topMargin: -root.theme.px(8); bottomMargin: -root.theme.px(8) } onScreen: root.looking }
    }
}
