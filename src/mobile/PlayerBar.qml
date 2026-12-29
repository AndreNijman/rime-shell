import QtQuick
import "../"

// What is playing, its cover, and the three buttons: the coloured block of Controls.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var player: HomeCards.player
    readonly property bool playing: HomeCards.playing
    readonly property bool here: root.player !== null && root.player.trackTitle !== ""
    readonly property string art: root.player ? root.player.trackArtUrl : ""
    readonly property real length: root.player && root.player.lengthSupported ? root.player.length : 0
    visible: root.here
    radius: root.theme.px(PhoneLook.corner.card)
    color: PhoneLook.block

    // Only told where it is while it is looked at.
    Timer { interval: 1000; repeat: true; running: root.visible && root.playing && root.length > 0 && MobileState.shade === 1; triggeredOnStart: true
            onTriggered: root.player.positionChanged() }

    // Its cover, a record that comes in from the corner.
    RoundClip {
        id: cover
        visible: root.art !== ""
        anchors.fill: parent; radius: root.radius
        RoundClip {
            x: parent.width - root.theme.px(69); y: -root.theme.px(54); width: root.theme.px(112); height: width; radius: width / 2
            Image { anchors.fill: parent; source: root.art; sourceSize: Phone.pixels(width, height); fillMode: Image.PreserveAspectCrop; asynchronous: true }
        }
    }
    Column {
        anchors { left: parent.left; leftMargin: root.theme.px(17); right: parent.right; rightMargin: root.theme.px(14); top: parent.top; topMargin: root.theme.px(17) }
        spacing: root.theme.px(2)
        Text {
            width: parent.width - (cover.visible ? root.theme.px(60) : 0); elide: Text.ElideRight; textFormat: Text.PlainText
            wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 0.95
            text: root.player ? root.player.trackTitle : ""; color: PhoneLook.blockInk
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.row); font.weight: Font.DemiBold
        }
        Text {
            visible: text !== ""
            width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
            text: root.player ? root.player.trackArtist || MobileVolume.output : ""; color: PhoneLook.blockSecond
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.label); font.weight: Font.Medium
        }
    }
    Rectangle {
        visible: root.length > 0
        anchors { left: parent.left; right: parent.right; bottom: keys.top; bottomMargin: root.theme.px(9); leftMargin: root.theme.px(17); rightMargin: root.theme.px(17) }
        height: root.theme.px(4); radius: height / 2; color: Qt.alpha(PhoneLook.blockInk, 0.26)
        Rectangle { width: root.length > 0 ? parent.width * Math.min(1, root.player.position / root.length) : 0; height: parent.height; radius: parent.radius; color: PhoneLook.blockInk }
    }
    component Press: TouchButton {
        id: press
        property string sign: ""
        property bool main: false
        width: Phone.touch; fill: press.main ? PhoneLook.blockInk : "transparent"
        LineSign { anchors.centerIn: parent; width: root.theme.px(25); height: width; name: press.sign; ink: press.main ? PhoneLook.block : PhoneLook.blockInk }
    }
    Item {
        id: keys
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12); bottomMargin: root.theme.px(13) }
        height: Phone.touch
        Press { sign: "prev"; name: "Previous"; enabled: root.player !== null && root.player.canGoPrevious; onTapped: root.player.previous() }
        Press { main: true; anchors.horizontalCenter: parent.horizontalCenter; sign: root.playing ? "pause" : "play"; name: root.playing ? "Pause" : "Play"
                enabled: root.player !== null && root.player.canTogglePlaying; onTapped: root.player.togglePlaying() }
        Press { anchors.right: parent.right; sign: "next"; name: "Next"; enabled: root.player !== null && root.player.canGoNext; onTapped: root.player.next() }
    }
}
