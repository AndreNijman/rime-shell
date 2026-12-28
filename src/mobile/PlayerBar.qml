import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import "../"
import "../services/players.js" as Players

// What is playing, in the colour of its own cover, and the three buttons.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var player: {
        const all = Mpris.players.values.filter(p => !/playerctld|kdeconnect|gsconnect/i.test(p.identity + p.dbusName))
        return all.find(p => p.playbackState === MprisPlaybackState.Playing) ?? Players.preferLocal(all)
    }
    readonly property bool playing: root.player !== null && root.player.playbackState === MprisPlaybackState.Playing
    readonly property bool here: root.player !== null && root.player.trackTitle !== ""
    readonly property string art: root.player ? root.player.trackArtUrl : ""
    readonly property real length: root.player && root.player.lengthSupported ? root.player.length : 0
    visible: root.here
    radius: root.theme.px(PhoneLook.corner.cover)
    // Dark enough for white letters, whatever the cover.
    readonly property color own: tones.colors[0] ?? "transparent"
    readonly property bool tinted: root.art !== "" && root.own.a > 0
    readonly property color ink: root.tinted ? PhoneLook.overArt : PhoneLook.ink
    color: !root.tinted ? PhoneLook.surface
         : Qt.hsla(Math.max(0, root.own.hslHue), Math.min(0.45, root.own.hslSaturation), PhoneLook.dark ? 0.3 : 0.36, 1)
    ColorQuantizer { id: tones; source: root.art; depth: 0; rescaleSize: 32 }

    // Only told where it is while it is looked at.
    Timer { interval: 1000; repeat: true; running: root.visible && root.playing && root.length > 0 && MobileState.shade === 1; triggeredOnStart: true
            onTriggered: root.player.positionChanged() }

    RoundClip {
        id: cover
        visible: root.art !== ""
        x: root.theme.px(14); y: x; width: root.theme.px(52); height: width; radius: root.theme.px(15)
        Image { anchors.fill: parent; source: root.art; sourceSize: Qt.size(width, height); fillMode: Image.PreserveAspectCrop; asynchronous: true }
    }
    Column {
        id: words
        anchors { left: cover.visible ? cover.right : parent.left; leftMargin: root.theme.px(cover.visible ? 11 : 18); right: parent.right; rightMargin: root.theme.px(14) }
        y: cover.visible ? cover.y + (cover.height - height) / 2 : root.theme.px(18)
        Text {
            width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
            wrapMode: Text.Wrap; maximumLineCount: cover.visible ? 1 : 2
            text: root.player ? root.player.trackTitle : ""; color: root.ink
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.entry); font.weight: Font.DemiBold
        }
        Text {
            visible: text !== ""
            width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
            text: root.player ? root.player.trackArtist || MobileVolume.output : ""; color: root.tinted ? Qt.alpha(root.ink, 0.72) : PhoneLook.second
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.state)
        }
    }
    Rectangle {
        visible: root.length > 0
        anchors { left: parent.left; right: parent.right; bottom: keys.top; bottomMargin: root.theme.px(6); leftMargin: root.theme.px(17); rightMargin: root.theme.px(17) }
        height: root.theme.px(4); radius: height / 2; color: Qt.alpha(root.ink, 0.28)
        Rectangle { width: root.length > 0 ? parent.width * Math.min(1, root.player.position / root.length) : 0; height: parent.height; radius: parent.radius; color: root.ink }
    }
    component Press: TouchButton {
        id: press
        property string sign: ""
        LineSign { anchors.centerIn: parent; width: root.theme.px(27); height: width; name: press.sign; ink: root.ink }
    }
    Item {
        id: keys
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12); bottomMargin: root.theme.px(10) }
        height: Phone.touch
        Press { sign: "prev"; name: "Previous"; enabled: root.player !== null && root.player.canGoPrevious; onTapped: root.player.previous() }
        Press { anchors.horizontalCenter: parent.horizontalCenter; sign: root.playing ? "pause" : "play"; name: root.playing ? "Pause" : "Play"
                enabled: root.player !== null && root.player.canTogglePlaying; onTapped: root.player.togglePlaying() }
        Press { anchors.right: parent.right; sign: "next"; name: "Next"; enabled: root.player !== null && root.player.canGoNext; onTapped: root.player.next() }
    }
}
