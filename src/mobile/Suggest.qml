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
    property string lead: "?"           // the word before it (OskService.leadTold)
    property var list: []               // for the word being typed, or the next one
    readonly property bool ahead: root.word === ""
    // Something was copied, and nothing has been typed in this field yet. What it
    // is stays where it is: only that there is text is asked for, and shown.
    property bool paste: false
    property var recent: []             // emoji, the last used first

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
    function forget() { root._wanted = true; root.mine = {}; root._dirty = false; root.list = []; file.setText("{}"); root.recent = []; smiles.setText("[]") }
    FileView {
        id: smiles
        path: root._wanted ? root._path.replace("words.json", "emoji.json") : ""
        printErrors: false
        onLoaded: { try { root.recent = JSON.parse(text()) ?? [] } catch (e) { console.warn("rime-mobile: the last emoji are not read: " + e) } }
    }
    readonly property Process _copied: Process {
        command: ["wl-paste", "--list-types"]
        stdout: StdioCollector { onStreamFinished: root.paste = root._fresh && /^(text\/plain|UTF8_STRING)/m.test(text) }
    }
    property bool _fresh: false
    function _learn(w) {
        if (w === "" || !dict.loaded) return
        const now = Words.learn(dict.text(), root.mine, w)
        if (now !== root.mine) { root.mine = now; root._dirty = true }
    }

    onOfferingChanged: {
        OskService.words(root.offering)
        root.word = ""; root.lead = "?"; root._ended = false; root._spaced = false
        root._begin(); root._look()
        if (root.offering) root._wanted = true
        // One write for all that was typed in a field.
        else if (root._dirty) { root._dirty = false; file.setText(JSON.stringify(root.mine)) }
    }

    function _begin() { root.paste = false; root._fresh = root.offering; if (root.offering && !_copied.running) _copied.running = true }
    function _typing() { root.paste = false; root._fresh = false }

    onLeadChanged: _soon.restart()
    // A thumb types faster than this is worth working out for each letter.
    onWordChanged: _soon.restart()
    readonly property Timer _soon: Timer { interval: 40; onTriggered: root._look() }
    function _look() {
        const now = !root.offering ? [] : root.word === "" ? Words.next(root.lead) : dict.loaded ? Words.suggest(dict.text(), root.mine, root.word) : []
        if (now.join("\n") !== root.list.join("\n")) root.list = now
    }

    readonly property Connections _osk: Connections {
        target: OskService
        function onWordTold(w) {
            if (root._ended && w === "") { root._ended = false; root._learn(root.word) }
            root.word = w
        }
        function onLeadTold(l) { root.lead = l }
        function onFieldChanged() { root.word = ""; root.lead = "?"; root._ended = false; root._spaced = false; root._begin() }
    }

    // ── The keys ────────────────────────────────────────────────────────────
    function typed(t) {
        root._typing()
        if (root.offering) {
            const stop = root._spaced && ".,!?;:".indexOf(t) >= 0
            root._spaced = false
            if (stop) { OskService.swap(" ", t + " "); return }
            root._ended = root.word !== "" && !Words.isWord(t)
        }
        OskService.type(t)
    }
    function key(name, mods) {
        root._typing()
        root._spaced = false; root._ended = false
        OskService.key(name, mods)
    }
    function wipe() { root._spaced = false; root._ended = false }
    function pick(w) {
        root._typing()
        if (root.word === "") OskService.type(w + " ")
        else { OskService.swap(root.word, w + " "); root._learn(w) }
        root._ended = false; root._spaced = true
    }
    function smile(e) {
        root._typing(); root._ended = false; root._spaced = false
        OskService.type(e)
        root.recent = [e].concat(root.recent.filter(x => x !== e)).slice(0, 24)
        smiles.setText(JSON.stringify(root.recent))
    }
    function pasteIt() { root._typing(); OskService.key("v", ["ctrl"]) }
}
