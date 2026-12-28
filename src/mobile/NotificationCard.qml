import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../"
import "../services"
import "lists.js" as Lists

// What one app has to say. Closed it is one line of the newest, open it is all of
// them with their buttons. Tapped it does what the app meant by it, thrown
// sideways it is dismissed.
Item {
    id: root

    property var notes: []              // the newest first
    property string name: ""
    readonly property ThemeSet theme: Phone.theme
    property bool open: true
    property bool foldable: false       // it can be opened and closed here
    signal folded()
    signal gone()

    readonly property var n: root.notes[0] ?? null
    readonly property int many: root.notes.length
    readonly property bool summed: !root.open && root.many > 1
    readonly property int main: Lists.mainOf(root.buttons.map(b => b.text))
    readonly property int most: 4       // rows; the rest are a number
    readonly property var buttons: root.n ? root.n.actions.filter(a => a.identifier !== "default" && a.text !== "").slice(0, 3) : []
    // A single short one has nothing more to show.
    readonly property bool hasMore: root.many > 1 || root.buttons.length > 0 || SettingsService.navButtons || said.truncated || root.open && said.lineCount > 1

    height: body.implicitHeight + root.theme.px(24)
    Behavior on height { enabled: root.foldable && MobileState.shadeOpen; NumberAnimation { duration: Motion.notificationShift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel } }

    function act(note) { MobileNotes.open(note); root.gone() }

    Accessible.role: Accessible.Button
    Accessible.name: root.n ? root.name + ", " + (root.many > 1 ? root.many + " notifications, " : "") + root.n.summary : ""
    Accessible.onPressAction: if (root.n) root.act(root.n)

    Rectangle {
        id: face
        width: parent.width; height: parent.height
        radius: root.theme.px(20)
        color: Theme.surfaceRaised
        clip: true
        opacity: 1 - Math.min(1, Math.abs(x) / Math.max(1, width))
        border.width: root.n && root.n.urgency === NotificationUrgency.Critical ? root.theme.px(2) : 0
        border.color: Theme.danger

        MouseArea { anchors.fill: parent; onClicked: if (root.n) root.act(root.n) }
        DragHandler {
            target: face
            yAxis.enabled: false
            property real speed: 0
            property bool told: false       // once a finger, however it wavers there
            onActiveTranslationChanged: {
                if (!active) return
                speed = centroid.velocity.x / Phone.width
                if (!told && Math.abs(face.x) > face.width * 0.35) { told = true; Haptics.play("tick") }
            }
            onActiveChanged: {
                if (active) { told = false; return }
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
            onFinished: if (away) { const all = root.notes.slice(); root.gone(); for (const n of all) n.dismiss() }
        }

        Column {
            id: body
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: root.theme.px(12)
                      leftMargin: root.theme.px(16); rightMargin: root.theme.px(16) }
            spacing: root.theme.px(3)
            Row {
                width: parent.width
                height: root.theme.px(20)
                spacing: root.theme.px(8)
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.theme.px(18); height: width
                    visible: status === Image.Ready
                    source: { IconService.revision
                              return root.n ? IconService.forNotification(root.n.appIcon, root.n.desktopEntry, root.n.appName) : "" }
                    sourceSize: Qt.size(width, height)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, body.width - more.width - when.width - root.theme.px(34)); elide: Text.ElideRight
                    text: root.name; textFormat: Text.PlainText; color: Theme.textSecondary
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(13)
                }
            }
            Text {
                width: parent.width - (more.visible ? root.theme.px(44) : 0); elide: Text.ElideRight
                text: !root.n ? "" : root.summed ? Lists.sumUp(root.notes.map(n => n.summary)) : root.n.summary; color: Theme.textPrimary
                textFormat: Text.PlainText
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold
            }
            Text {
                id: said
                visible: text !== ""
                width: parent.width; elide: Text.ElideRight; wrapMode: Text.Wrap
                maximumLineCount: !root.open ? 1 : root.many > 1 ? 2 : 6
                text: !root.n ? "" : (root.summed && root.n.summary !== root.notes[1].summary ? root.n.summary + "  " : "") + MobileNotes.plain(root.n.body); color: Theme.textSecondary
                textFormat: Text.PlainText
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(14)
            }
            // The older ones, a line each and a finger high.
            Repeater {
                model: root.open ? root.notes.slice(1, root.most) : []
                Item {
                    id: older
                    required property var modelData
                    width: body.width; height: Phone.touch
                    Rectangle { width: parent.width; height: 1; color: Theme.outlineSoft }
                    Text {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight; textFormat: Text.PlainText
                        text: older.modelData.summary + (older.modelData.body !== "" ? "  " + MobileNotes.plain(older.modelData.body) : "")
                        color: Theme.textPrimary; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(14)
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.act(older.modelData) }
                }
            }
            Text {
                visible: root.open && root.many > root.most
                text: "and " + (root.many - root.most) + " more"; color: Theme.textSecondary
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(13)
            }
            TouchButton {
                visible: SettingsService.navButtons && root.open
                label: "Dismiss"; name: "Dismiss " + root.name; fill: Theme.surfaceHigh
                onTapped: { slide.to = face.width * 1.1; slide.away = true; slide.start() }
            }
            Row {
                visible: root.open && root.buttons.length > 0
                topPadding: root.theme.px(6)
                spacing: root.theme.px(8)
                Repeater {
                    model: root.buttons
                    TouchButton {
                        required property var modelData
                        required property int index
                        width: (body.width - root.theme.px(8) * (root.buttons.length - 1)) / root.buttons.length
                        label: modelData.text; fill: index === root.main ? Theme.active : Theme.surfaceHigh
                        ink: index === root.main ? Theme.onAccent : Theme.textPrimary
                        onTapped: { modelData.invoke(); root.gone() }
                    }
                }
            }
        }

        Text {
            id: when
            anchors { right: more.visible ? more.left : parent.right; rightMargin: more.visible ? 0 : root.theme.px(16)
                      top: parent.top; topMargin: root.theme.px(12) }
            height: root.theme.px(20); verticalAlignment: Text.AlignVCenter
            text: root.n ? MobileNotes.timeOf(root.n) : ""; color: Theme.textSecondary
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(13); font.features: { "tnum": 1 }
        }
        // How many, and the way to see them.
        TouchButton {
            id: more
            visible: root.foldable && root.hasMore
            anchors { right: parent.right; rightMargin: root.theme.px(4); top: parent.top; topMargin: -root.theme.px(2) }
            trailingGlyph: true
            label: root.many > 1 ? String(root.many) : ""
            glyph: root.open ? "󰅃" : "󰅀"; glyphSize: root.theme.fs(18)
            ink: Theme.textSecondary
            name: (root.open ? "Close " : "Show all from ") + root.name
            onTapped: root.folded()
        }
    }
}
