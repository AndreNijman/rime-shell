import QtQuick
import QtQuick.Shapes
import "../"
import "../nexus"
import "../services"
import "state"
import "ink.js" as Ink
import "plates.js" as Plates

// The top of the screen, small, for Settings → Appearance → Shape: the bar's own
// parts and the quick settings' own panel, with what they say right now, in the
// style and the shape in use. Nothing here is a drawing of the bar, so nothing
// here can differ from it. It is looked at and not used: it takes no pointer and
// no key. Named by file, as the bar itself is (windows/BarHost.qml).
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    readonly property real k: root.theme.scale
    readonly property var  s: BarState.style
    readonly property bool hung: root.s.y === 0
    readonly property bool seen: root.visible && NexusState.open
    readonly property real barH: root.theme.px(root.s.bar)

    enabled: false
    clip: true
    Accessible.ignored: true

    // Smaller than life, so that both sides and the middle have their room; and
    // smaller still while the middle holds more than that.
    readonly property real zoom: Math.min(0.72, root.width / Math.max(1, plates.groupWidth + 2 * (right.width + root.theme.px(40))))

    Item {
        id: stage
        width: root.width / root.zoom; height: root.height / root.zoom
        scale: root.zoom
        transformOrigin: Item.TopLeft

        Image {
            // The top of the whole screen's picture, not one cut to this strip.
            width: stage.width; height: ink.outH
            source: ink._fallback ? ink._still : ink.wall !== "" ? "file://" + ink.wall : ""
            sourceSize.width: Math.ceil(root.width)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        BarInk {
            id: ink
            outW: stage.width; outH: Math.round(stage.width * Screen.height / Math.max(1, Screen.width))
            barH: root.barH
            sideW: root.theme.px(330); midW: root.theme.px(460)
        }
        component Shade: BarShade {
            height: root.barH + root.theme.px(20)
            width: Math.round(stage.width * (root.s.solid ? 0.62 : 0.42))
        }
        Shade { judgement: ink.inkLeft; side: "left" }
        Shade { anchors.right: parent.right; judgement: ink.inkRight; side: "right" }
        Shade {
            visible: !root.s.solid
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(Ink.middle(plates.group.x3 - plates.group.x0, root.k))
            judgement: ink.inkMiddle; side: "middle"
        }

        // The quick settings, open and at rest (BarSlot and BarBody move them).
        Shape {
            id: body
            objectName: "pictureBody"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            readonly property var plate: ({ l: plates.group.x0, r: plates.group.x3, y: root.s.y * root.k, h: root.s.h * root.k })
            readonly property var rest: Plates.rest("right", root.hung, panel.width, panel.item ? panel.item.fullHeight : 0,
                                                    stage.width, stage.height, body.plate, root.k, 0, 0)
            readonly property var paths: panel.item ? Plates.outline({ l: body.rest.l, r: body.rest.r, y: body.rest.y, h: body.rest.h, dl: 0, dr: 0, dy: 0, dh: 0 },
                                                                     "right", root.hung, stage.width, body.plate, root.k) : ["", ""]
            ShapePath { strokeWidth: -1; fillColor: Theme.background; PathSvg { path: body.paths[0] } }
            ShapePath { strokeWidth: -1; fillColor: Theme.background; PathSvg { path: body.paths[1] } }
        }
        Loader {
            id: panel
            x: body.rest.x; y: body.rest.y
            width: panel.item ? Math.max(panel.item.panelWidth, root.hung ? right.width + right.anchors.rightMargin + root.theme.px(14) : 0) : 0
            source: "panels/QuickPanel.qml"
            onLoaded: {
                item.screenName = Screen.name
                item.pad = Qt.binding(() => ({ top: (root.hung ? root.s.bar + 10 : 16) * root.k, side: 16 * root.k, bottom: 16 * root.k }))
                item.shown = Qt.binding(() => root.seen)
                item.opened()
            }
        }

        BarLeft {
            id: left
            objectName: "pictureLeft"
            x: root.theme.px(14)
            screenName: Screen.name
            onLight: ink.inkLeft.dark
            ink: ink.inkLeft.dark ? Ink.DARK : Ink.LIGHT
            room: (stage.width - plates.groupWidth) / 2 - plates.flare - root.theme.px(14)
        }
        // On the panel's black white, as the bar's own are.
        BarRight {
            id: right
            objectName: "pictureRight"
            anchors { right: parent.right; rightMargin: root.theme.px(12) }
            screenName: Screen.name
            onLight: root.hung ? !Theme.darkSurface : ink.inkRight.dark
            ink: root.hung ? Theme.textPrimary : ink.inkRight.dark ? Ink.DARK : Ink.LIGHT
        }
        BarPlates {
            id: plates
            objectName: "picturePlates"
            width: stage.width
            picture: true
            screenName: Screen.name
            ink: ink.inkMiddle.dark ? Ink.DARK : Ink.LIGHT
        }
    }
}
