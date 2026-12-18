import QtQuick
import Quickshell.Io
import "../"
import "../../components"

// Dashboard Home tab — layout only.
//
//  ┌──────────────┬───────────────────────────┬──────────────┐
//  │ ProfileCard  │  ClockCard                │              │
//  ├──────────────┤                           │ QuickSettings│
//  │ CalendarCard │  PlayerCard               │ (brightness  │
//  │              │                           │  + toggles)  │
//  └──────────────┴───────────────────────────┴──────────────┘

Item {
    id: root

    // Handed down from the owning window and forwarded to the cards that hold
    // pollers, so they stop when the dashboard is not in front of a user.
    property bool onScreen: false

    readonly property int colW:    210
    // Quick settings take a little more of a wide Dashboard: at 210 px a tile
    // is 98 px, and "Screen Recording" did not fit one at 1920x1080 even at
    // the 9 px the label may shrink to. 26 % of the width, 210 to 240.
    readonly property int qsW: Math.max(root.colW, Math.min(240, Math.round(root.width * 0.26)))
    readonly property int gap:       8
    readonly property int profileH: 160
    readonly property int clockH:   220

    // ── Avatar path ───────────────────────────────────────────────────────────
    // A picture the user chose (Settings → Appearance → Profile picture), or,
    // by default, a still of the wallpaper.
    property string _avatarPath: ""
    function _currentAvatar() {
        return SettingsService.avatarFile !== "" ? SettingsService.avatarFile : root._staticJpg
    }
    Connections {
        target: SettingsService
        function onAvatarFileChanged() { root._avatarPath = root._currentAvatar() }
    }
    property string _staticJpg:  ""   // resolved once: $HOME/.curr_wall_static.jpg

    // Resolve $HOME once, then set the fixed path.
    // Both gif (magick frame) and non-gif (symlink) cases now land at the
    // same ~/.curr_wall_static.jpg so no readlink resolution is needed.
    Process {
        command: ["bash", "-c", "echo $HOME"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var h = line.trim()
                if (h === "") return
                root._staticJpg  = h + "/.curr_wall_static.jpg"
                root._avatarPath = root._currentAvatar()
            }
        }
    }

    // Re-arm the image on every successful apply.
    // Because the path never changes, Qt's image cache would serve the old
    // texture. Clearing _avatarPath for one frame then restoring it forces
    // the Image to re-read the file from disk.
    Connections {
        target: WallpaperService
        function onWallpaperApplied(path) {
            if (SettingsService.avatarFile !== "") return    // a chosen picture does not follow the wallpaper
            root._avatarPath = ""
            reloadTimer.restart()
        }
    }

    Timer {
        id: reloadTimer
        interval: 0
        repeat:   false
        onTriggered: root._avatarPath = root._currentAvatar()
    }

    // ── Left column ───────────────────────────────────────────────────────────
    Item {
        id: leftCol
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; topMargin: root.gap }
        width: root.colW

        ProfileCard {
            id: profileCard
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: root.profileH
            avatarPath: root._avatarPath
        }

        CalendarCard {
            anchors {
                left: parent.left; right: parent.right
                top: profileCard.bottom; topMargin: root.gap
                bottom: parent.bottom
            }
        }
    }

    // ── Center column ─────────────────────────────────────────────────────────
    Item {
        id: centerCol
        anchors {
            left:  leftCol.right;  leftMargin:  root.gap
            right: rightCard.left; rightMargin: root.gap
            top:   parent.top;     bottom:      parent.bottom
            topMargin: root.gap
        }

        ClockCard {
            id: clockCard
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: root.clockH
            onScreen: root.onScreen
        }

        PlayerCard {
            anchors {
                left:   parent.left;  right:  parent.right
                top:    clockCard.bottom; topMargin: root.gap
                bottom: parent.bottom
            }
        }
    }

    // ── Right column — QuickSettings fills full height ────────────────────────
    // Declared last: Tab follows declaration order, and reading order is left,
    // centre, right (the centre column anchors to this one by id either way).
    QuickSettings {
        id: rightCard
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: root.gap }
        width: root.qsW
        onScreen: root.onScreen
    }
}
