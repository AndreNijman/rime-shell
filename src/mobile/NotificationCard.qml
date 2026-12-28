import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../"
import "../services"

// One notification: tapped it does what the app meant by it, thrown sideways it
// is dismissed.
Item {
    id: root

    required property var notification
    readonly property ThemeSet theme: Phone.theme
    readonly property var n: root.notification
    property bool compact: false
    signal gone()

    height: body.implicitHeight + root.theme.px(28)

    readonly property var buttons: root.n ? root.n.actions.filter(a => a.identifier !== "default" && a.text !== "") : []
    function open() {
        if (!root.n) return
        for (const a of root.n.actions)
            if (a.identifier === "default") { a.invoke(); MobileState.setShade(false); root.gone(); return }
        const e = (DesktopEntries.byId(root.n.desktopEntry) ?? DesktopEntries.heuristicLookup(root.n.appName))
        if (e) { const n = root.n; MobileState.setShade(false); MobileState.launch(e); n.dismiss() }
        root.gone()
    }

    Accessible.role: Accessible.Button
    Accessible.name: root.n ? root.n.appName + ": " + root.n.summary : ""
    Accessible.onPressAction: root.open()

    Rectangle {
        id: face
        width: parent.width; height: parent.height
        radius: root.theme.px(22)
        color: Theme.surfaceRaised
        opacity: 1 - Math.min(1, Math.abs(x) / width)
        border.width: root.n && root.n.urgency === NotificationUrgency.Critical ? root.theme.px(2) : 0
        border.color: Theme.danger

        MouseArea { anchors.fill: parent; onClicked: root.open() }
        DragHandler {
            target: face
            yAxis.enabled: false
            property real speed: 0
            onActiveTranslationChanged: if (active) speed = centroid.velocity.x / Phone.width
            onActiveChanged: {
                if (active) return
                const out = Math.abs(face.x) > face.width * 0.35 || Math.abs(speed) > 1 && speed * face.x > 0
                slide.to = out ? (face.x > 0 ? 1 : -1) * face.width * 1.1 : 0
                slide.away = out
                slide.start()
            }
        }
        NumberAnimation {
            id: slide
            property bool away: false
            target: face; property: "x"; duration: Motion.notificationShift
            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
            onFinished: if (away && root.n) { const n = root.n; root.gone(); n.dismiss() }
        }

        Column {
            id: body
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: root.theme.px(14) }
            spacing: root.theme.px(4)
            Row {
                width: parent.width
                spacing: root.theme.px(10)
                Image {
                    id: icon
                    width: root.theme.px(20); height: width
                    visible: status === Image.Ready
                    source: { IconService.revision
                              return root.n ? IconService.forNotification(root.n.appIcon, root.n.desktopEntry, root.n.appName) : "" }
                    sourceSize: Qt.size(width, height)
                }
                Text {
                    text: root.n ? root.n.appName || "Notification" : ""
                    color: Theme.textSecondary
                    font.family: Theme.fontUi; font.pixelSize: root.theme.fs(13)
                }
            }
            Text {
                width: parent.width; elide: Text.ElideRight; maximumLineCount: root.compact ? 1 : 2; wrapMode: Text.Wrap
                text: root.n ? root.n.summary : ""; color: Theme.textPrimary
                textFormat: Text.PlainText
                font.family: Theme.fontUi; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold
            }
            Text {
                visible: text !== ""
                width: parent.width; elide: Text.ElideRight; maximumLineCount: root.compact ? 2 : 6; wrapMode: Text.Wrap
                // Shown as text: a tag is not a way to draw on the phone.
                text: root.n ? root.n.body.replace(/<[^>]*>/g, "") : ""; color: Theme.textSecondary
                textFormat: Text.PlainText
                font.family: Theme.fontUi; font.pixelSize: root.theme.fs(14)
            }
            Row {
                visible: root.buttons.length > 0
                spacing: root.theme.px(4)
                Repeater {
                    model: root.buttons.slice(0, 3)
                    TouchButton {
                        required property var modelData
                        label: modelData.text; ink: Theme.accentText
                        onTapped: { modelData.invoke(); root.gone() }
                    }
                }
            }
        }
    }
}
