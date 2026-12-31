import QtQuick
import Quickshell.Services.SystemTray
import "../"
import "../components"
import "../modules/Right"

// Background apps, behind a chevron. They unfold to its left, so the chevron
// stays under the pointer.
Row {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property color ink
    property bool open: false
    readonly property int count: SystemTray.items.values.length
    visible: root.count > 0

    Item {
        height: root.theme.px(36)
        width: Math.max(0, unfold.value)
        clip: true
        visible: width > 0.5
        SpringFollower { id: unfold; role: "page"; target: root.open ? apps.width : 0 }
        Row {
            id: apps
            anchors.right: parent.right
            Repeater {
                model: SystemTray.items
                delegate: BarButton {
                    id: app
                    required property var modelData
                    ink: root.ink
                    interactive: root.open
                    label: app.modelData.tooltipTitle || app.modelData.title || app.modelData.id || "Background app"
                    open: menu.visible
                    onActivated: {
                        if (app.modelData.onlyMenu) { if (app.modelData.hasMenu) menu.toggle() }
                        else app.modelData.activate()
                    }
                    Image {
                        width: root.theme.px(17); height: width
                        source: app.modelData.icon
                        sourceSize.width: Math.ceil(width * Screen.devicePixelRatio)
                        sourceSize.height: sourceSize.width
                        fillMode: Image.PreserveAspectFit
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: if (app.modelData.hasMenu) menu.toggle()
                    }
                    TapHandler {
                        acceptedButtons: Qt.MiddleButton
                        onTapped: app.modelData.secondaryActivate()
                    }
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        orientation: Qt.Vertical | Qt.Horizontal
                        onWheel: e => {
                            const sideways = Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y)
                            app.modelData.scroll(sideways ? e.angleDelta.x : e.angleDelta.y, sideways)
                        }
                    }
                    TrayMenu { id: menu; target: app; menu: app.modelData.menu }
                }
            }
        }
    }
    BarButton {
        objectName: "barTray"
        ink: root.ink
        open: root.open
        label: root.open ? "Hide background apps" : "Background apps, " + root.count + " running"
        tip: root.open ? "Hide background apps"
           : root.count === 1 ? "1 app running in the background" : root.count + " apps running in the background"
        onActivated: root.open = !root.open
        BarIcon {
            name: "chevron"; color: root.ink; size: root.theme.px(16)
            rotation: root.open ? -90 : 0
            Behavior on rotation { MotionMove { role: "state" } }
        }
    }
}
