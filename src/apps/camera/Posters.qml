import QtQuick
import Quickshell
import Quickshell.Io

// The first picture of each film, made once and kept.
QtObject {
    id: root
    property string folder: ""
    property var _have: ({})
    property var _due: []
    readonly property string _cache: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/rime-camera/posters"
    // "" until there is one.
    function of(name) {
        if (root._have[name] !== undefined) return root._have[name]
        if (root._due.indexOf(name, make.running ? 1 : 0) < 0) { root._due.push(name); Qt.callLater(root._next) }
        return ""
    }
    // A film is in the folder from its first moment, and only now whole.
    function again(name) { const have = Object.assign({}, root._have); delete have[name]; root._have = have; root.of(name) }
    function _next() {
        if (make.running || root._due.length === 0) return
        make.name = root._due[0]
        make.command = ["sh", "-c", '[ -s "$2" ] && exit 0; mkdir -p "${2%/*}" && "${RIME_FFMPEG:-ffmpeg}" -v error -y -i "$1" -frames:v 1 -vf "scale=720:720:force_original_aspect_ratio=decrease" -f mjpeg "$2.part" </dev/null && mv "$2.part" "$2"', "poster", root.folder + "/" + make.name, root._cache + "/" + make.name + ".jpg"]
        make.running = true
    }
    readonly property Process _make: Process {
        id: make
        property string name: ""
        onExited: code => {
            root._due.shift()
            const have = Object.assign({}, root._have); have[make.name] = code === 0 ? "file://" + root._cache + "/" + make.name + ".jpg" : ""
            root._have = have
            Qt.callLater(root._next)
        }
    }
}
