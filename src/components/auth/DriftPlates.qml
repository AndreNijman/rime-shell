import QtQuick
import QtQuick.Shapes
import "../../bar/plates.js" as Plates
import "../../theme/roles.js" as Roles

// ─────────────────────────────────────────────────────────────────────────────
// DriftPlates — the two black plates of Drift's login screen: one hanging from
// the middle of the top edge, where the bar's clock will be, and a dock growing
// out of the bottom edge, which the login fields sit in.
//
// The login screen (rime-os files/desktop/rime-greet/GreetSurface.qml) loads
// this file from /usr/share/rime-shell, as it does PasswordShapes.qml, so its
// plates are the bar's own outline (bar/plates.js) at the lock screen's sizes
// (windows/Lockscreen.qml). Everything it imports is by relative path, so it
// loads outside the shell too. It draws and nothing else: what stands on the
// plates is the login screen's.
// ─────────────────────────────────────────────────────────────────────────────
Item {
    id: root

    property real topWidth:   190
    property real topHeight:  38
    property real dockWidth:  404
    property real dockHeight: 142

    component Plate: Shape {
        id: plate
        property real wide
        property real tall
        property real corner
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Roles.BLACK.background
            strokeWidth: 0
            PathSvg {
                path: Plates.layout(Plates.style("drift"), plate.width / 2, plate.wide, 0, 0, 1).plates
                          .map(p => Plates.path(p, 0, plate.tall, plate.tall, plate.corner, 0)).join("")
            }
        }
    }

    Plate {
        objectName: "driftTopPlate"
        wide: root.topWidth; tall: root.topHeight; corner: 12
    }
    Plate {
        objectName: "driftDock"
        wide: root.dockWidth; tall: root.dockHeight; corner: 22
        transform: Scale { origin.y: root.height / 2; yScale: -1 }
    }
}
