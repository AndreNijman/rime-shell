import QtQuick
import Quickshell
import Quickshell.Widgets
import "../"
import "../services"

// The open apps as cards, the last used first, older ones to the left. The same
// strip is the app itself leaving the screen under a finger (lift 0 .. 1).
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    readonly property bool choosing: MobileState.view === "switcher" && !MobileState.gesturing
    // A card is the screen between the two bars, at this size.
    readonly property real size: 1 - 0.3 * MobileState.lift
    readonly property real cardW: Phone.width
    readonly property real cardH: Phone.height - Phone.statusHeight - Phone.navHeight

    function step(by) { MobileState.centreOn(MobileState.index + by); MobileState.settleSlide() }

    // Sideways through the cards; let go, the nearest one takes the middle.
    MouseArea {
        id: strip
        anchors.fill: parent
        enabled: root.choosing
        property real x0: 0
        property real slide0: 0
        TouchSpeed {
            id: finger
            onLifted: vx => {
                const by = (MobileState.slide + vx * 0.18) / MobileState.pitch
                MobileState.centreOn(MobileState.index + Math.round(by))
                MobileState.settleSlide(vx)
            }
        }
        onPressed: m => { x0 = m.x; slide0 = MobileState.slide }
        onPositionChanged: m => {
            finger.mine = true
            MobileState.dragSlide(slide0 + m.x - x0)
        }
        onCanceled: { finger.mine = false; MobileState.settleSlide() }
        onClicked: m => { if (Math.abs(m.x - x0) < root.theme.px(8)) MobileState.goHome() }
    }

    Repeater {
        id: cards
        model: ScriptModel { values: MobileState.recents }
        Item {
            id: card
            required property var modelData
            required property int index
            readonly property string shot: String(MobileState.shotFor(card.modelData))
            readonly property var entry: MobileState.entryFor(card.modelData)

            property real seat: index
            Behavior on seat { enabled: root.choosing; NumberAnimation { duration: Motion.selection
                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel } }
            function away() { throwAway.start() }
            property real thrown: 0         // pushed up and away, px

            width: root.cardW; height: root.cardH
            x: (Phone.width - width) / 2 - (card.seat - MobileState.index) * MobileState.pitch + MobileState.slide
            y: Phone.statusHeight - Phone.height * 0.02 * MobileState.lift + card.thrown
            scale: root.size
            visible: x > -width * 1.2 && x < Phone.width * 1.2
            opacity: 1 + Math.min(0, card.thrown) / (Phone.height * 0.7)

            Accessible.role: Accessible.Button
            Accessible.name: MobileState.nameFor(card.modelData)
            Accessible.onPressAction: MobileState.openApp(card.modelData)

            ClippingRectangle {
                anchors.fill: parent
                radius: root.theme.px(32) * Math.min(1, MobileState.lift * 3)
                color: Theme.surfaceRaised
                Image {
                    anchors.fill: parent
                    source: card.shot
                    // One without the keyboard under it is shorter, and starts at the top.
                    fillMode: implicitWidth > implicitHeight ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                    verticalAlignment: Image.AlignTop
                }
                AppIcon {
                    visible: card.shot === ""
                    anchors.centerIn: parent
                    width: root.theme.px(96); height: width
                    entry: card.entry; fallback: MobileState.nameFor(card.modelData)
                }
            }
            // Its name, over the card, once it is a card.
            Row {
                anchors { bottom: parent.top; bottomMargin: root.theme.px(14); horizontalCenter: parent.horizontalCenter }
                opacity: Math.max(0, MobileState.lift * 2 - 1)
                spacing: root.theme.px(12)
                AppIcon { width: root.theme.px(36); height: width; entry: card.entry; fallback: MobileState.nameFor(card.modelData) }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: MobileState.nameFor(card.modelData); color: Theme.textPrimary
                    font.family: Theme.fontUi; font.pixelSize: root.theme.fs(21); font.weight: Font.DemiBold
                }
            }

            // Up throws it away, a tap opens it, sideways is the strip's.
            DragHandler {
                target: null
                enabled: root.choosing
                xAxis.enabled: false
                property real speed: 0
                onActiveTranslationChanged: if (active) {
                    speed = centroid.velocity.y / Phone.height
                    card.thrown = Math.min(0, activeTranslation.y)
                }
                onActiveChanged: {
                    if (active) return
                    if (card.thrown < -Phone.height * 0.18 || speed < -0.7) { throwAway.start(); return }
                    comeBack.start()
                }
            }
            TapHandler {
                enabled: root.choosing
                gesturePolicy: TapHandler.DragThreshold
                onTapped: MobileState.openApp(card.modelData)
            }
            NumberAnimation { id: comeBack; target: card; property: "thrown"; to: 0; duration: Motion.selection
                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
            SequentialAnimation {
                id: throwAway
                NumberAnimation { target: card; property: "thrown"; to: -Phone.height; duration: Motion.surfaceExitSmall
                    easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardAccel }
                ScriptAction { script: { card.modelData.close(); stayed.start() } }
            }
            // An app may ask before it closes ("save changes?"): then it is
            // still here, and is shown again with its question.
            Timer { id: stayed; interval: 1500; onTriggered: { card.thrown = 0; MobileState.openApp(card.modelData) } }
        }
    }

    Row {
        anchors { bottom: parent.bottom; bottomMargin: Phone.navHeight + root.theme.px(28); horizontalCenter: parent.horizontalCenter }
        spacing: root.theme.px(12)
        opacity: root.choosing ? Math.max(0, MobileState.lift * 2 - 1) : 0
        enabled: root.choosing
        visible: opacity > 0
        TouchButton {
            visible: SettingsService.navButtons; enabled: MobileState.index < MobileState.recents.length - 1
            fill: Theme.surfaceHigh; glyph: "󰅁"; name: "Older app"
            onTapped: root.step(1)
        }
        TouchButton {
            width: root.theme.px(SettingsService.navButtons ? 112 : 132)
            fill: Theme.surfaceHigh; label: "Close"
            name: MobileState.recents[MobileState.index] ? "Close " + MobileState.nameFor(MobileState.recents[MobileState.index]) : "Close"
            onTapped: { const c = cards.itemAt(MobileState.index); if (c) c.away() }
        }
        TouchButton {
            width: root.theme.px(SettingsService.navButtons ? 112 : 132)
            fill: Theme.surfaceHigh; label: "Close all"
            onTapped: { for (const t of MobileState.recents.slice()) t.close() }
        }
        TouchButton {
            visible: SettingsService.navButtons; enabled: MobileState.index > 0
            fill: Theme.surfaceHigh; glyph: "󰅂"; name: "Newer app"
            onTapped: root.step(-1)
        }
    }
}
