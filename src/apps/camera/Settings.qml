import QtQuick
import Quickshell
import Quickshell.Io

// What stays as it was left: ~/.config/rime-camera/settings.json. Written a
// moment after the last change, and by nobody else.
QtObject {
    id: root
    property var camera: null
    property int timer: 0
    property string flash: "off"
    property bool grid: false
    property bool counts: false
    property bool zebra: false
    property bool peaking: false
    property var liked: []              // looks, by id

    readonly property var _own: ["timer", "flash", "grid", "counts", "zebra", "peaking", "liked"]
    readonly property var _cams: ["aspect", "filmAspect", "look", "strength", "raw", "format", "steady", "rate", "lines", "mic", "micShift", "matching", "lates", "trails", "seconds"]
    property bool _read: false
    property string _was: ""
    function _all() { const out = {}; for (const k of root._own) out[k] = root[k]; for (const k of root._cams) out[k] = root.camera[k]; return JSON.stringify(out) }
    function _load(text) {
        let o = {}
        try { o = JSON.parse(text) || {} } catch (e) { }
        const put = (on, k) => { if (typeof o[k] === typeof on[k] && Array.isArray(o[k]) === Array.isArray(on[k])) on[k] = o[k] }
        for (const k of root._own) put(root, k)
        for (const k of root._cams) put(root.camera, k)
        root._was = root._all(); root._read = true
    }
    function later() { if (root._read) _soon.restart() }
    onTimerChanged: root.later()
    onFlashChanged: root.later()
    onGridChanged: root.later()
    onCountsChanged: root.later()
    onZebraChanged: root.later()
    onPeakingChanged: root.later()
    onLikedChanged: root.later()
    readonly property Connections _heard: Connections { target: root.camera; function onChanged() { root.later() } }
    readonly property Timer _soon: Timer { interval: 400; onTriggered: { const now = root._all(); if (now !== root._was) { root._was = now; _file.setText(now) } } }
    readonly property FileView _file: FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/rime-camera/settings.json"
        blockLoading: true; printErrors: false; atomicWrites: true
        onLoaded: root._load(text())
        onLoadFailed: root._load("")
    }
}
