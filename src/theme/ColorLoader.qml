import QtQuick
import Quickshell
import Quickshell.Io
import "roles.js" as Roles

// ============================================================
// ColorsLoader — watches ~/.cache/rime-shell/colors.json
// and exposes parsed color properties.
//
// Not a singleton. Instantiated as a property inside Theme.qml.
// Theme.qml reads loader.background, loader.active etc.
// ============================================================

QtObject {
    id: root

    // ── Parsed colors (with fallbacks matching original palette) ──────────────
    property color background: root._phone ? "#1a282a" : Roles.BLACK.background
    property color active:     "#a6d0f7"
    property color text:       "#cdd6f4"
    property color subtext:    "#94e2d5"
    property color icon:       "#cdd6f4"
    property color border:     "#ffffff"
    property color iconFont:   "#2f8d97"

    property var _base: ({})
    property var custom: ({})
    property string _home: ""
    readonly property var _keys: ["background", "active", "text", "subtext", "icon", "border", "iconFont"]

    // ── File watchers ─────────────────────────────────────────────────────────
    property var _file: FileView {
        id: colorsFile
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root._parse(colorsFile.text())
    }

    property var _customFile: FileView {
        id: customFile
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root._parseCustom(customFile.text())
    }

    property var _writeProc: Process {
        command: []
        running: false
    }

    property var _homeProc: Process {
        command: ["bash", "-c", "echo $HOME"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var h = line.trim()
                if (h !== "") {
                    root._home = h
                    colorsFile.path = h + "/.cache/rime-shell/colors.json"
                    customFile.path = h + "/.config/rime-shell/src/user_data/custom-colors.json"
                }
            }
        }
    }

    // The background is pure black unless a custom one is set, whatever the
    // wallpaper and the colour scheme. Not where the palette is a light one:
    // its text is dark. And not on the phone, which has its own look.
    readonly property bool _phone: Quickshell.env("RIME_PHONE") === "1"
    function _defaultBackground(v) {
        return !root._phone && root._validHex(v) && Roles.luminance(Roles.hex(v)) < 0.18 ? Roles.BLACK.background : v
    }

    // ── Parsers ───────────────────────────────────────────────────────────────
    function _validHex(v) {
        return typeof v === "string" && /^#[0-9a-fA-F]{6}$/.test(v)
    }

    function _apply() {
        for (var i = 0; i < root._keys.length; i++) {
            var k = root._keys[i]
            var c = root._validHex(root.custom[k]) ? root.custom[k]
                  : (k === "icon" && root._base.text) ? root._base.text
                  : (k === "background") ? root._defaultBackground(root._base.background)
                  : root._base[k]
            if (c) root[k] = c
        }
    }

    function _parse(raw) {
        if (!raw || raw.trim() === "") return
        try {
            var obj = JSON.parse(raw)
            root._base = obj || {}
            root._apply()
        } catch (e) {
            // Malformed JSON — keep fallback values
        }
    }

    function _parseCustom(raw) {
        if (!raw || raw.trim() === "") { root.custom = ({}); root._apply(); return }
        try {
            var obj = JSON.parse(raw)
            var next = {}
            for (var i = 0; i < root._keys.length; i++) {
                var k = root._keys[i]
                if (obj && root._validHex(obj[k])) next[k] = obj[k].toLowerCase()
            }
            root.custom = next
            root._apply()
        } catch (e) {
            // Malformed JSON — ignore
        }
    }

    function _saveCustom() {
        if (!root._home) return
        var path = root._home + "/.config/rime-shell/src/user_data/custom-colors.json"
        var payload = JSON.stringify(root.custom, null, 2) + "\n"
        root._writeProc.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"", "_", path, payload]
        root._writeProc.running = true
    }

    function setCustom(key, hex) {
        if (root._keys.indexOf(key) < 0 || !root._validHex(hex)) return
        var next = Object.assign({}, root.custom)
        next[key] = hex.toLowerCase()
        root.custom = next
        root._apply()
        root._saveCustom()
    }

    function resetCustom(key) {
        if (!root.custom || root.custom[key] === undefined) return
        var next = Object.assign({}, root.custom)
        delete next[key]
        root.custom = next
        root._apply()
        root._saveCustom()
    }

    function clearCustom() {
        root.custom = ({})
        root._apply()
        root._saveCustom()
    }
}
