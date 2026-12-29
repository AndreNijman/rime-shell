import QtQuick
import "../"
import "../services"

// The coloured card on home and what is under it (HomeCards.qml). Slid aside, the
// next one comes up and this one goes to the back. What is under the first shows
// only its edge, so no more than two are ever written out.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property bool whole: true           // nothing over it is see-through, so nor is it
    readonly property int count: HomeCards.cards.length
    property string first: ""           // the one on top, by its key; "" for what matters most
    readonly property var cards: {
        const all = HomeCards.cards, at = Math.max(0, all.findIndex(c => c.key === root.first))
        return all.slice(at).concat(all.slice(0, at))
    }
    // A new question, or a timer just started, comes on top by itself.
    readonly property string lead: root.count > 0 ? HomeCards.cards[0].key : ""
    onLeadChanged: if (root.lead === "asks" || root.lead === "timer") root.first = ""

    readonly property real deep: root.theme.px(138)
    readonly property real under: root.theme.px(13)
    implicitHeight: root.deep + root.under * Math.min(2, root.count - 1)
    layer.enabled: !root.whole && !Phone.painted

    // How far the first has gone aside: the others come up by as much.
    readonly property real gone: Math.min(1, Math.abs(slide.value) / (300 * root.theme.scale))
    Glide { id: slide; role: "release"; epsilon: 0.5; onSettled: root._dealt() }
    property bool dealing: false
    function _dealt() {
        if (!root.dealing) return
        root.dealing = false
        root.first = root.cards[1]?.key ?? ""
        slide.hold(0)
    }
    function deal(way, speed) { root._dealt(); root.dealing = true; slide.role = "homeBack"; slide.run(way * 470 * root.theme.scale, speed) }

    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }

    component Card: Rectangle {
        id: card
        property var of: null
        property real seen: 1           // of what is written on it
        width: root.width; height: root.deep; radius: root.theme.px(PhoneLook.corner.card)
        color: PhoneLook.block
        transformOrigin: Item.Bottom
        Item {
            anchors { fill: parent; leftMargin: root.theme.px(PhoneLook.inset); rightMargin: root.theme.px(PhoneLook.inset); topMargin: root.theme.px(PhoneLook.pad); bottomMargin: root.theme.px(PhoneLook.pad) }
            opacity: card.seen; visible: card.of !== null && opacity > 0
            Text {
                anchors { left: parent.left; right: aside.left; rightMargin: root.theme.px(12) }
                text: card.of?.small ?? ""; textFormat: Text.PlainText; elide: Text.ElideRight
                color: PhoneLook.blockSecond; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small); font.weight: Font.Medium
            }
            Text {
                anchors { left: parent.left; right: aside.left; rightMargin: root.theme.px(12); bottom: parent.bottom }
                text: card.of?.title ?? ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                color: PhoneLook.blockInk; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.card); font.weight: Font.DemiBold
                font.letterSpacing: -0.02 * root.theme.fs(PhoneLook.text.card); lineHeight: 0.95
            }
            Item {
                id: aside
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: digits.visible ? digits.width : push.visible ? push.width : 0
                TallDigits {
                    id: digits
                    visible: text !== ""
                    text: card.of?.digits ?? ""; ink: PhoneLook.blockInk
                    // Narrow, beside a column of icons, it is not as tall.
                    height: root.theme.px(root.width > root.theme.px(340) ? 98 : 74); width: implicitWidth
                    anchors.verticalCenter: parent.verticalCenter
                }
                Rectangle {
                    id: push
                    visible: card.of !== null && card.of.sign !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.theme.px(60); height: width; radius: width / 2; color: PhoneLook.blockInk
                    LineSign { anchors.centerIn: parent; width: root.theme.px(26); height: width; name: card.of?.sign ?? ""; ink: PhoneLook.block }
                }
            }
        }
    }
    Card {
        visible: root.count > 2
        color: root.mix(PhoneLook.stack3, PhoneLook.stack2, root.gone)
        y: root.under * (2 - root.gone); scale: 0.86 + 0.07 * root.gone
    }
    Card {
        visible: root.count > 1
        of: root.cards[1] ?? null; seen: Math.max(0, (root.gone - 0.4) / 0.6)
        color: root.mix(PhoneLook.stack2, PhoneLook.block, root.gone)
        y: root.under * (1 - root.gone); scale: 0.93 + 0.07 * root.gone
    }
    Card {
        id: top
        visible: root.count > 0
        of: root.cards[0] ?? null
        // What rings is the one lit card on the screen (AlarmCard.qml).
        color: ClockService.ringing.length > 0 ? PhoneLook.stack2 : PhoneLook.block
        Behavior on color { ColorAnimation { duration: Motion.softLift } }
        x: slide.value; rotation: slide.value / root.theme.scale / 45
        Accessible.role: Accessible.Button
        Accessible.name: of ? [of.title, of.digits, of.small].filter(w => w).join(", ") : ""
        Accessible.onPressAction: if (of) of.run()
        TapHandler { gesturePolicy: TapHandler.DragThreshold; onTapped: if (top.of && !root.dealing) top.of.run() }
    }
    DragHandler {
        id: drag
        target: null
        yAxis.enabled: false
        enabled: root.count > 1
        property real from: 0
        property real speed: 0
        onActiveTranslationChanged: if (active) { speed = centroid.velocity.x; slide.hold(from + activeTranslation.x) }
        onActiveChanged: {
            if (active) { root._dealt(); from = slide.value; speed = 0; return }
            const at = slide.value + speed * 0.12
            if (Math.abs(at) > 130 * root.theme.scale) { Haptics.play("tick"); root.deal(Math.sign(at), speed) } else { slide.role = "release"; slide.run(0, speed) }
        }
    }
}
