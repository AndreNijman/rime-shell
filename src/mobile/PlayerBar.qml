import QtQuick
import Quickshell.Services.Mpris
import "../"
import "../services/players.js" as Players

// What is playing, where it comes out, and the three buttons.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var player: {
        const all = Mpris.players.values.filter(p => !/playerctld|kdeconnect|gsconnect/i.test(p.identity + p.dbusName))
        return all.find(p => p.playbackState === MprisPlaybackState.Playing) ?? Players.preferLocal(all)
    }
    readonly property bool playing: root.player !== null && root.player.playbackState === MprisPlaybackState.Playing
    visible: root.player !== null && root.player.trackTitle !== ""
    height: root.theme.px(64); radius: root.theme.px(22)
    color: Theme.surfaceRaised

    Column {
        anchors { left: parent.left; leftMargin: root.theme.px(16); right: keys.left; verticalCenter: parent.verticalCenter }
        Text {
            width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
            text: root.player ? root.player.trackTitle : ""; color: Theme.textPrimary
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold
        }
        Text {
            width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
            text: [root.player ? root.player.trackArtist : "", MobileVolume.output].filter(t => t).join(" · "); color: Theme.textSecondary
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(13)
        }
    }
    Row {
        id: keys
        anchors { right: parent.right; rightMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
        TouchButton { glyph: "󰒮"; name: "Previous"; enabled: root.player !== null && root.player.canGoPrevious; onTapped: root.player.previous() }
        TouchButton {
            glyph: root.playing ? "󰏤" : "󰐊"; name: root.playing ? "Pause" : "Play"
            fill: Theme.active; ink: Theme.onAccent
            enabled: root.player !== null && root.player.canTogglePlaying; onTapped: root.player.togglePlaying()
        }
        TouchButton { glyph: "󰒭"; name: "Next"; enabled: root.player !== null && root.player.canGoNext; onTapped: root.player.next() }
    }
}
