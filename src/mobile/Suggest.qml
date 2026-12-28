pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../services"
import "words.js" as Words

// ─────────────────────────────────────────────────────────────────────────────
// Suggest — the three words above the keys, and what the keyboard remembers.
//
// All of it happens here on the phone: a word list that ships with the shell
// (words/en.txt) and the words this person has typed before, with how often,
// in user_data/mobile-words.json. No sentences, no app names, no times. Nothing
// from a password, a PIN, an address or a terminal, nor from a field its app
// marks as sensitive.
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    readonly property bool offering: SettingsService.suggestWords && OskService.open && OskService.fieldActive && !OskService.control
                                     && OskService.purpose === "text" && !OskService.secret && (MobileState.view === "app" || MobileNotes.replyTo !== null)
    property string word: ""
    property var list: []

    property var mine: ({})
    property bool _dirty: false
    property bool _ended: false         // a space or a stop was typed: the word before it is done
    property bool _spaced: false        // the last space was ours, and gives way to a stop

    // ── The words ───────────────────────────────────────────────────────────
    // Not read before there is a field to type in, and then once.
    FileView { id: dict; path: root._wanted ? Quickshell.shellDir + "/src/mobile/words/en.txt" : ""; onLoaded: root._look() }
    property bool _wanted: false
    readonly property string _path: Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/mobile-words.json"
    FileView {
        id: file
        path: root._wanted ? root._path : ""
        printErrors: false              // none yet is not an error
        onLoaded: { try { root.mine = JSON.parse(text()) ?? {} } catch (e) { console.warn("rime-mobile: the keyboard's words are not read: " + e) } }
        onSaved: Quickshell.execDetached(["chmod", "600", root._path])
        onSaveFailed: error => console.warn("rime-mobile: the keyboard's words were not saved: " + FileViewError.toString(error))
    }
    function forget() { root._wanted = true; root.mine = {}; root._dirty = false; root.list = []; file.setText("{}") }
    function _learn(w) {
        if (w === "" || !dict.loaded) return
        const now = Words.learn(dict.text(), root.mine, w)
        if (now !== root.mine) { root.mine = now; root._dirty = true }
    }

    onOfferingChanged: {
        OskService.words(root.offering)
        root.word = ""; root.list = []; root._ended = false; root._spaced = false
        if (root.offering) root._wanted = true
        // One write for all that was typed in a field.
        else if (root._dirty) { root._dirty = false; file.setText(JSON.stringify(root.mine)) }
    }

    // A thumb types faster than this is worth working out for each letter.
    onWordChanged: _soon.restart()
    readonly property Timer _soon: Timer { interval: 40; onTriggered: root._look() }
    function _look() {
        const now = root.offering && dict.loaded && root.word !== "" ? Words.suggest(dict.text(), root.mine, root.word) : []
        if (now.join("\n") !== root.list.join("\n")) root.list = now
    }

    readonly property Connections _osk: Connections {
        target: OskService
        function onWordTold(w) {
            if (root._ended && w === "") { root._ended = false; root._learn(root.word) }
            root.word = w
        }
        function onFieldChanged() { root.word = ""; root._ended = false; root._spaced = false }
    }

    // ── The keys ────────────────────────────────────────────────────────────
    function typed(t) {
        if (root.offering) {
            const stop = root._spaced && ".,!?;:".indexOf(t) >= 0
            root._spaced = false
            if (stop) { OskService.swap(" ", t + " "); return }
            root._ended = root.word !== "" && !Words.isWord(t)
        }
        OskService.type(t)
    }
    function key(name, mods) {
        root._spaced = false; root._ended = false
        OskService.key(name, mods)
    }
    function wipe() { root._spaced = false; root._ended = false }
    function pick(w) {
        if (root.word === "") return
        OskService.swap(root.word, w + " ")
        root._learn(w)
        root._ended = false; root._spaced = true; root.list = []
    }
}
