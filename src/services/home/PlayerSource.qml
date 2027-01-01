import QtQuick
import Quickshell.Services.Mpris
import "../players.js" as Players

// The music the Dashboard's player shows: which players there are, which one is
// chosen, its track and where it stands. PlayerCard.qml (classic) and
// bar/panels/HomePlayer.qml (the new top bar's) are views of it.
Item {
    id: root

    // Somebody can see it: only then does it count the seconds.
    property bool live: true
    onLiveChanged: if (root.live && root.player) root.player.positionChanged()

    // ── Source blocklist ──────────────────────────────────────────────────────
    readonly property var _blocked: [
        "kdeconnect", 
        "gsconnect", 
        "playerctld",
        "plasma-browser-integration"
    ]

    // Explicit count tracker — forces filteredPlayers to re-evaluate whenever
    // a player joins or leaves the MPRIS list.
    property int _mprisCount: Mpris.players.values.length

    readonly property var filteredPlayers: {
        var _dep = root._mprisCount  // explicit dependency on list size changes
        var result = []
        var vals = Mpris.players.values
        for (var i = 0; i < vals.length; i++) {
            var id = (vals[i].identity || "").toLowerCase()
            var isBlocked = false
            
            for (var j = 0; j < root._blocked.length; j++) {
                if (id.indexOf(root._blocked[j]) !== -1) {
                    isBlocked = true
                    break
                }
            }
            
            // A video is not this card's (players.js, isMusic).
            if (!isBlocked && Players.isMusic(vals[i])) {
                result.push(vals[i])
            }
        }
        return result
    }

    property int selectedPlayerIndex: 0

    onFilteredPlayersChanged: {
        // Prefer keeping the same player object selected after list change.
        var oldPlayer = root.player
        if (oldPlayer) {
            for (var i = 0; i < root.filteredPlayers.length; i++) {
                if (root.filteredPlayers[i] === oldPlayer) {
                    root.selectedPlayerIndex = i
                    return
                }
            }
        }
        // Fallback: clamp to valid range
        if (root.selectedPlayerIndex >= root.filteredPlayers.length)
            root.selectedPlayerIndex = Math.max(0, root.filteredPlayers.length - 1)
    }

    // ── MPRIS ─────────────────────────────────────────────────────────────────
    readonly property var player: root.filteredPlayers.length > 0
                                  ? root.filteredPlayers[root.selectedPlayerIndex] : null

    readonly property bool   isPlaying: root.player?.playbackState === MprisPlaybackState.Playing ?? false
    readonly property string artUrl:    root.player?.trackArtUrl ?? ""

    readonly property string title: {
        var t = root.player?.trackTitle
        return (t && t !== "") ? t : "Nothing Playing"
    }
    readonly property string artist: {
        var a = root.player?.trackArtists
        if (!a) return ""
        if (typeof a === "string") return a
        if (typeof a.join === "function") return a.join(", ")
        return a.toString()
    }

    readonly property real length:   root.player?.length   ?? 0
    readonly property real position: root.player?.position ?? 0

    property real _pos: 0
    onPositionChanged: root._pos = position

    Timer {
        interval: 1000; running: root.live && root.isPlaying; repeat: true
        onTriggered: {
            if (root.length > 0)
                root._pos = Math.min(root._pos + 1, root.length)
        }
    }

    function _fmt(sec) {
        var s = Math.floor(sec)
        return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60)
    }

    readonly property real _progress: root.length > 0 ? root._pos / root.length : 0

    // ── Player icon helper ────────────────────────────────────────────────────
    function _playerIcon(player) {
        if (!player) return "♪"
        var id = (player.identity || "").toLowerCase()
        if (id.indexOf("spotify")  !== -1) return ""
        if (id.indexOf("firefox")  !== -1) return ""
        if (id.indexOf("chromium") !== -1) return ""
        if (id.indexOf("chrome")   !== -1) return ""
        if (id.indexOf("brave")    !== -1) return ""
        if (id.indexOf("youtube")  !== -1) return ""
        return "♪"
    }

    // ── Player label helper ───────────────────────────────────────────────────
    function _playerLabel(player) {
        if (!player) return "—"
        var id = (player.identity || "").toLowerCase()
        if (id.indexOf("spotify")  !== -1) return "Spotify"
        if (id.indexOf("firefox")  !== -1) return "Firefox"
        if (id.indexOf("chromium") !== -1) return "Chromium"
        if (id.indexOf("chrome")   !== -1) return "Chrome"
        if (id.indexOf("brave")    !== -1) return "Brave"
        if (id.indexOf("youtube")  !== -1) return "YouTube"
        if (id.indexOf("edge")     !== -1) return "Edge"
        if (id.indexOf("opera")    !== -1) return "Opera"
        if (id.indexOf("vivaldi")  !== -1) return "Vivaldi"
        return player.identity || "Player"
    }
}
