import QtQuick
import Quickshell
import "../"
import "../../"

// The picture beside the person's name: the one they chose, else the wallpaper.
QtObject {
    id: root
    property string path: root._now()
    readonly property string _wall: Quickshell.env("HOME") + "/.curr_wall_static.jpg"
    function _now() { return SettingsService.avatarFile !== "" ? SettingsService.avatarFile : root._wall }
    property Connections _set: Connections {
        target: SettingsService
        function onAvatarFileChanged() { root.path = root._now() }
    }
    // Same path, another picture: an Image only reloads when its source changes.
    property Connections _wallpaper: Connections {
        target: WallpaperService
        function onWallpaperApplied(path) {
            if (SettingsService.avatarFile !== "") return
            root.path = ""
            root._again.restart()
        }
    }
    property Timer _again: Timer { interval: 0; onTriggered: root.path = root._now() }
}
