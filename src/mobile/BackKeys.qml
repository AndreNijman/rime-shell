pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "gestures.js" as Gestures

// The key that is "back" to an app, where it is not Alt+Left. The packages that
// bring the apps say so, each in a file of its own:
//
//     /etc/xdg/rime-shell/mobile-back.d/*.json    { "org.gnome.Calendar": "Escape" }
//
// (or the same under another of $XDG_CONFIG_DIRS). Read once, as the shell starts.
Singleton {
    id: root
    property var _keys: ({})
    function keyFor(appId) { return Gestures.backKey(appId, root._keys) }

    readonly property Process _read: Process {
        running: true
        // The least important directory first, and in each the files by name: the
        // last to name an app is the one that counts.
        command: ["sh", "-c", 'IFS=:; set -f; dirs=; for d in ${XDG_CONFIG_DIRS:-/etc/xdg}; do dirs="$d${dirs:+:$dirs}"; done; '
            + 'for d in $dirs; do set +f; for f in "$d"/rime-shell/mobile-back.d/*.json; do [ -r "$f" ] && { cat -- "$f"; printf "\\036"; }; done; set -f; done; :']
        stdout: StdioCollector {
            onStreamFinished: {
                const all = {}
                for (const file of text.split("\x1e")) {
                    if (file.trim() === "") continue
                    try { Object.assign(all, Gestures.readBackKeys(JSON.parse(file))) }
                    catch (e) { console.warn("rime-mobile: a file in mobile-back.d is not read: " + e) }
                }
                root._keys = all
            }
        }
    }
}
