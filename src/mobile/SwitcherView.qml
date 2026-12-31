import QtQuick
import Quickshell
import "../"
import "../services"
import "gestures.js" as Gestures

// The open apps as cards, the last used first, older ones to the left. The same
// strip is the app itself leaving the screen under a finger (MobileState).
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    readonly property bool choosing: MobileState.view === "switcher" && !MobileState.gesturing
    readonly property real far: 190 * root.theme.scale      // up here a card is let go of
    // Every one of them at once, with home coming back behind them.
    property bool clearing: false
    signal tidy()
    function clear() {
        root.clearing = true
        for (let i = 0; i < cards.count; i++) cards.itemAt(i).away()
        MobileState.clearCards()
    }
    Connections {
        target: MobileState
        function onCleared() { root.tidy(); root.clearing = false }
    }

    function step(by) { MobileState.centreOn(MobileState.index + by); MobileState.settleSlide() }

    // Sideways through the cards; let go, the nearest one takes the middle.
    MouseArea {
        id: strip
        anchors.fill: parent
        enabled: root.choosing
        property real x0: 0
        property real y0: 0
        property real slide0: 0
        // Pushed up where a card is on its way to: it is meant for that one,
        // which goes without waiting to be there.
        readonly property real up: y0 - mouseY
        readonly property bool pushed: up > root.far / 2 && up > 2 * Math.abs(mouseX - x0) && Math.abs(x0 - width / 2) < MobileState.cardW / 2
        TouchSpeed {
            id: finger
            onLifted: vx => {
                const next = cards.itemAt(MobileState.index)
                if (strip.pushed && next) { MobileState.settleSlide(); next.away(); return }
                const by = (MobileState.slide + vx * Gestures.AHEAD) / MobileState.pitch
                const was = MobileState.index
                MobileState.centreOn(MobileState.index + Math.round(by))
                if (MobileState.index !== was) Haptics.play("tick")
                MobileState.settleSlide(vx)
            }
        }
        onPressed: m => { x0 = m.x; y0 = m.y; slide0 = MobileState.slide }
        onPositionChanged: m => {
            finger.mine = true
            // Past the last one on either side it gives less and less.
            const at = slide0 + m.x - x0, most = 90 * root.theme.scale
            const old = (MobileState.recents.length - 1 - MobileState.index) * MobileState.pitch, young = -MobileState.index * MobileState.pitch
            MobileState.dragSlide(at > old ? old + Gestures.give(at - old, most) : at < young ? young + Gestures.give(at - young, most) : at)
        }
        onCanceled: { finger.mine = false; MobileState.settleSlide() }
        onClicked: m => { if (Math.hypot(m.x - x0, m.y - y0) < root.theme.px(8)) MobileState.goHome() }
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

            readonly property bool front: card.index === MobileState.index
            // The others close up where one has gone.
            readonly property real seat: at.value
            Glide { id: at; role: "appSide"; epsilon: 0.001; Component.onCompleted: hold(card.index) }
            onIndexChanged: if (root.choosing) at.run(card.index); else at.hold(card.index)
            // Pushed up and away, px.
            readonly property real thrown: throwing.value
            Glide {
                id: throwing
                role: "homeBack"; epsilon: 0.5
                onValueChanged: if (card.leaving && !root.clearing && value < -0.8 * Phone.height) card.close()
            }
            property bool leaving: false
            function away(speed) { leaving = true; throwing.role = root.clearing ? "clearAway" : "homeBack"; throwing.run(-Phone.height, speed) }
            function close() {
                if (!leaving) return
                leaving = false
                card.modelData.close()
                stayed.start()
            }
            Connections { target: root; function onTidy() { card.close() } }

            readonly property bool into: MobileState.view === "home" && !root.clearing
            width: body.width; height: body.height
            x: MobileState.cardX - (card.seat - MobileState.index) * MobileState.pitch - width / 2
            y: MobileState.cardY + card.thrown - height / 2
            z: card.front ? 1 : 0
            visible: opacity > 0 && x > -width * 1.2 && x < Phone.width * 1.2
            opacity: Math.max(0, 1 + Math.min(0, card.thrown) / (Phone.height * 0.77))
                     * (!card.into ? 1 : !card.front ? Math.max(0, 1 - 3 * MobileState.home)
                        : MobileState.landing !== null && MobileState.landing.on ? 1 : Math.min(1, 4 * MobileState.full))

            Accessible.role: Accessible.Button
            Accessible.name: MobileState.nameFor(card.modelData)
            Accessible.onPressAction: MobileState.openApp(card.modelData)

            AppCard {
                id: body
                wide: MobileState.cardW; full: MobileState.full; flat: !card.front
                entry: card.entry; fallback: MobileState.nameFor(card.modelData); shot: card.shot
                docked: MobileState.landing !== null && MobileState.landing.top === card.modelData && MobileState.landing.docked
                head: Strips.of(card.modelData).top; foot: Strips.of(card.modelData).bottom
            }
            // Its name, over the card, once it is a card.
            Row {
                anchors { bottom: parent.top; bottomMargin: root.theme.px(14) + root.theme.scale * 16 * (1 - MobileState.choice); horizontalCenter: parent.horizontalCenter }
                opacity: MobileState.choice; visible: opacity > 0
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
                property real from: 0
                onActiveTranslationChanged: {
                    if (!active) return
                    throwing.hold(Math.min(0, from + activeTranslation.y))
                    if (!told && card.thrown < -root.far) { told = true; Haptics.play("tick") }
                }
                onActiveChanged: if (active) { told = false; card.leaving = false; from = card.thrown; pace.mine = true }
                                 else Qt.callLater(() => { if (pace.mine) { pace.mine = false; throwing.run(0) } })
            }
            // Thrown, it goes on at the finger's speed.
            TouchSpeed {
                id: pace
                onLifted: (vx, vy) => { if (card.thrown + vy * Gestures.AHEAD < -root.far) card.away(vy); else throwing.run(0, vy) }
            }
            TapHandler {
                enabled: root.choosing
                gesturePolicy: TapHandler.DragThreshold
                onTapped: MobileState.openApp(card.modelData)
            }
            // An app may ask before it closes ("save changes?"): then it is
            // still here, and is shown again with its question.
            Timer { id: stayed; interval: 1500; onTriggered: { throwing.hold(0); MobileState.openApp(card.modelData) } }
        }
    }

    Row {
        anchors { bottom: parent.bottom; bottomMargin: Phone.navHeight + root.theme.px(28); horizontalCenter: parent.horizontalCenter }
        spacing: root.theme.px(12)
        transform: Translate { y: root.theme.scale * 40 * (1 - MobileState.choice) }
        opacity: MobileState.choice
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
            onTapped: root.clear()
        }
        TouchButton {
            visible: SettingsService.navButtons; enabled: MobileState.index > 0
            fill: PhoneLook.surface; ink: PhoneLook.ink; glyph: "󰅂"; name: "Newer app"
            onTapped: root.step(-1)
        }
    }
}
