import QtQuick
import Quickshell
import "../"
import "../services"

// The open apps as cards, the last used first, older ones to the left. The same
// strip is the app itself leaving the screen under a finger (lift 0 .. 1).
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    readonly property bool choosing: MobileState.view === "switcher" && !MobileState.gesturing
    // A card is the screen between the two bars, at this size.
    readonly property real size: Math.max(0.5, 1 - 0.3 * MobileState.lift)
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
                const was = MobileState.index
                MobileState.centreOn(MobileState.index + Math.round(by))
                if (MobileState.index !== was) Haptics.play("tick")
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

            // Going home it shrinks into its icon, a square by then; coming back, out
            // of it. Home is growing to its full size meanwhile (MobileStage).
            readonly property var icon: MobileState.landing !== null && MobileState.landing.top === card.modelData ? MobileState.landing : null
            readonly property real into: card.icon ? MobileState.home : 0
            function onHome(v, all) { return all / 2 + (v - all / 2) * MobileState.homeSize }
            function mix(a, b) { return a + (b - a) * card.into }

            width: root.cardW; height: card.mix(root.cardH, root.cardW)
            x: card.mix((Phone.width - width) / 2 - (card.seat - MobileState.index) * MobileState.pitch + MobileState.slide,
                        card.icon ? card.onHome(card.icon.x + card.icon.size / 2, Phone.width) - width / 2 : 0)
            y: card.mix(Phone.statusHeight - Phone.height * 0.02 * MobileState.lift + card.thrown + root.cardH / 2,
                        card.icon ? card.onHome(card.icon.y + card.icon.size / 2, Phone.height) : 0) - height / 2
            scale: card.mix(root.size, card.icon ? card.icon.size * MobileState.homeSize / width : 0)
            z: card.icon ? 1 : 0
            visible: x > -width * 1.2 && x < Phone.width * 1.2
            opacity: (1 + Math.min(0, card.thrown) / (Phone.height * 0.7))
                     * (card.icon ? 1 : 1 - MobileState.home)

            Accessible.role: Accessible.Button
            Accessible.name: MobileState.nameFor(card.modelData)
            Accessible.onPressAction: MobileState.openApp(card.modelData)

            // The strip over it goes with it, until it is a card.
            Rectangle {
                visible: opacity > 0 && card.index === MobileState.index && !card.icon
                anchors { left: parent.left; right: parent.right; bottom: parent.top }
                height: Phone.statusHeight; color: Strips.top
                opacity: 1 - 4 * MobileState.lift
            }
            RoundClip {
                anchors.fill: parent
                radius: card.mix(root.theme.px(PhoneLook.corner.card) * Math.min(1, MobileState.lift * 3), width * 0.3)
                color: PhoneLook.iconGround
                Image {
                    width: parent.width; height: root.cardH
                    source: card.shot
                    // One without the keyboard under it is shorter, and starts at the top.
                    fillMode: implicitWidth > implicitHeight ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                    verticalAlignment: Image.AlignTop
                }
                AppIcon {
                    visible: opacity > 0
                    opacity: card.shot === "" ? 1 : Math.max(0, Math.min(1, card.into * 2.5 - 1))
                    anchors.centerIn: parent
                    width: card.shot === "" ? card.mix(root.theme.px(96), parent.width) : parent.width; height: width
                    entry: card.entry; fallback: MobileState.nameFor(card.modelData)
                }
            }
            // Its name, over the card, once it is a card.
            Row {
                anchors { bottom: parent.top; bottomMargin: root.theme.px(14); horizontalCenter: parent.horizontalCenter }
                opacity: Math.max(0, MobileState.lift * 2 - 1) * Math.max(0, 1 - MobileState.home * 3)
                spacing: root.theme.px(12)
                AppIcon { width: root.theme.px(36); height: width; entry: card.entry; fallback: MobileState.nameFor(card.modelData) }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: MobileState.nameFor(card.modelData); color: PhoneLook.overPicture; style: Text.Outline; styleColor: PhoneLook.wordEdge
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.heading); font.weight: Font.DemiBold
                }
            }

            // Up throws it away, a tap opens it, sideways is the strip's.
            DragHandler {
                target: null
                enabled: root.choosing
                xAxis.enabled: false
                property bool told: false       // once a finger, however it wavers there
                onActiveTranslationChanged: {
                    if (!active) return
                    card.thrown = Math.min(0, activeTranslation.y)
                    if (!told && card.thrown < -Phone.height * 0.18) { told = true; Haptics.play("tick") }
                }
                onActiveChanged: if (active) { told = false; comeBack.stop(); pace.mine = true }
                                 else Qt.callLater(() => { if (pace.mine) { pace.mine = false; comeBack.start() } })
            }
            // Thrown, it goes on at the finger's speed.
            TouchSpeed {
                id: pace
                onLifted: (vx, vy) => {
                    const speed = vy / Phone.height
                    if (speed > 0.7 || card.thrown > -Phone.height * 0.18 && speed > -0.7) { comeBack.start(); return }
                    fly.duration = Math.min(Motion.surfaceExitSmall, 1000 * (1 + card.thrown / Phone.height) / Math.max(1, -speed))
                    fly.easing.bezierCurve = speed < -0.7 ? Motion.standardDecel : Motion.standardAccel
                    throwAway.start()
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
                NumberAnimation { id: fly; target: card; property: "thrown"; to: -Phone.height; duration: Motion.surfaceExitSmall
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
        opacity: root.choosing ? Math.max(0, MobileState.lift * 2 - 1) * (1 - MobileState.home) : 0
        enabled: root.choosing
        visible: opacity > 0
        TouchButton {
            visible: SettingsService.navButtons; enabled: MobileState.index < MobileState.recents.length - 1
            fill: PhoneLook.surface; ink: PhoneLook.ink; glyph: "󰅁"; name: "Older app"
            onTapped: root.step(1)
        }
        TouchButton {
            visible: SettingsService.navButtons        // a swipe up does it otherwise
            width: root.theme.px(112)
            fill: PhoneLook.surface; ink: PhoneLook.ink; label: "Close"
            name: MobileState.recents[MobileState.index] ? "Close " + MobileState.nameFor(MobileState.recents[MobileState.index]) : "Close"
            onTapped: { const c = cards.itemAt(MobileState.index); if (c) c.away() }
        }
        TouchButton {
            width: root.theme.px(SettingsService.navButtons ? 112 : 132)
            fill: PhoneLook.surface; ink: PhoneLook.ink; label: "Close all"
            onTapped: { for (const t of MobileState.recents.slice()) t.close() }
        }
        TouchButton {
            visible: SettingsService.navButtons; enabled: MobileState.index > 0
            fill: PhoneLook.surface; ink: PhoneLook.ink; glyph: "󰅂"; name: "Newer app"
            onTapped: root.step(-1)
        }
    }
}
