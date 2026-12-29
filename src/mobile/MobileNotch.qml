import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import "../"
import "../services"
import "gestures.js" as Gestures

// What the phone says by itself: the camera's notch grows by a notification, a
// line about something that did not work, or the volume as the side keys change
// it, and folds back. The window exists only while there is something in it.
PanelWindow {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var notification: null
    // The newest of what can be said, or "" for nothing.
    readonly property string says: LockState.locked ? "" : MobileState.notice !== "" ? "line"
                                 : MobileState.shadeOpen ? "" : MobileVolume.showing ? "volume" : root.notification !== null ? "note" : ""
    // While it folds back it still says what it said.
    property string shown: ""
    property var note: null
    property string line: ""
    function take() {
        if (root.says === "") return
        root.shown = root.says
        if (root.says === "note") root.note = root.notification
        if (root.says === "line") root.line = MobileState.notice
    }
    onSaysChanged: { root.take(); at.role = root.says !== "" ? "notch" : "notchClose"; at.run(root.says !== "" ? 1 : 0) }
    onNotificationChanged: root.take()
    Connections { target: MobileState; function onNoticeChanged() { root.take() } }

    Glide { id: at; role: "notch"; epsilon: 0.003; onSettled: if (at.value === 0) { root.shown = ""; root.note = null } }
    readonly property real grown: Math.max(0, at.value)

    screen: Phone.screen
    visible: Phone.here && !LockState.locked && (root.says !== "" || root.grown > 0)
    anchors.top: true
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Math.min(Phone.width, root.theme.px(387 + 36)); implicitHeight: root.theme.px(190)
    color: "transparent"
    WlrLayershell.namespace: "rime-mobile-notch"
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region { item: root.says !== "" ? touchable : nothing }
    Item { id: nothing }
    Item { id: touchable; anchors.horizontalCenter: parent.horizontalCenter; width: root.fullWide; height: root.fullDeep }

    Connections {
        target: NotificationService
        function onNotificationAdded(n) {
            // An alarm has a card of its own (AlarmScreen.qml).
            if (ClockService.available && n.urgency === NotificationUrgency.Critical && n.hints["x-rime-key"] === "rime-clock") return
            root.notification = n; bye.restart()
        }
        function onListChanged() { if (root.notification && NotificationService.list.indexOf(root.notification) < 0) root.notification = null }
    }
    // Seen in Controls, it is not said again after them.
    Connections { target: MobileState; function onShadeOpenChanged() { if (MobileState.shadeOpen) root.notification = null } }
    Timer { id: bye; interval: root.notification && root.notification.urgency === NotificationUrgency.Critical ? 15000 : 5000
            onTriggered: root.notification = null }

    readonly property real fullWide: root.shown === "line" ? Math.max(root.theme.px(160), Math.min(root.theme.px(379), words.implicitWidth + root.theme.px(52))) : root.theme.px(387)
    readonly property real fullDeep: Math.min(root.height, root.shown === "line" ? words.y + words.height + root.theme.px(16)
                                   : root.shown === "volume" ? root.theme.px(46 + 52 + 16) : card.item ? card.item.height : root.theme.px(107))
    NotchShape {
        id: shape
        anchors.fill: parent
        visible: root.grown > 0
        color: PhoneLook.notice
        wide: root.theme.scale * Gestures.notchWidth(root.grown, root.fullWide / root.theme.scale, 1.7)
        deep: root.theme.px(Gestures.CAMERA.deep) + (root.fullDeep - root.theme.px(Gestures.CAMERA.deep)) * root.grown
    }
    Item {
        x: (root.width - width) / 2; width: Math.max(1, shape.wide); height: Math.max(1, shape.deep)
        clip: root.grown < 0.998
        Item {
            x: (parent.width - width) / 2; width: root.fullWide; height: root.fullDeep
            y: -root.theme.px(12) * (1 - Math.min(1, root.grown))
            opacity: Math.max(0, Math.min(1, 2.6 * (root.grown - 0.45)))
            Loader {
                id: card
                width: parent.width
                active: root.shown === "note" && root.note !== null
                sourceComponent: NotificationCard { arriving: true; room: root.grown < 0.998 ? shape.deep + root.theme.px(12) * (1 - root.grown) : Infinity; notes: [root.note]; name: MobileNotes.nameFor(root.note); width: card.width; onGone: root.notification = null }
            }
            Text {
                id: words
                visible: root.shown === "line"
                y: root.theme.px(46)
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, root.theme.px(379 - 52)); horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                text: root.line; textFormat: Text.PlainText; color: PhoneLook.dusk.ink
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.row); font.weight: Font.DemiBold
            }
            TouchSlider {
                visible: root.shown === "volume"
                x: root.theme.px(18); y: root.theme.px(46); width: parent.width - 2 * x
                glyph: MobileVolume.glyph; name: "Volume"; value: MobileVolume.value
                track: PhoneLook.noticeHigh; fill: PhoneLook.dusk.on; ink: PhoneLook.dusk.inkOn
                onMoved: v => { MobileVolume.set(v); MobileVolume.stay() }
                onGlyphTapped: MobileVolume.toggleMute()
            }
        }
    }
    // Pushed up, it goes; it is still in Controls. Pulled down, it is there with
    // its buttons: once the finger is up, or its touch would be lost.
    DragHandler {
        target: null; xAxis.enabled: false; enabled: root.shown === "note"
        onActiveTranslationChanged: if (active && activeTranslation.y < -root.theme.px(16)) root.notification = null
        onActiveChanged: if (!active && root.notification && persistentTranslation.y > root.theme.px(24)) MobileNotes.show(root.notification)
    }
}
