import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// A session's terminal. A tap brings the keyboard, a drag scrolls, and two
// fingers apart or together set the size of the text.
AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
    property string computer: ""
    property var session: 0
    property var started: 0
    readonly property var s: Link.session(root.computer, root.session, root.started)
    readonly property string phase: term.frame.phase
    title: term.frame.title || (root.s ? root.s.name : "Terminal")
    fixed: true
    Component.onDestruction: Link.ask("term_close")

    property bool opened: false
    function open() {
        root.opened = true
        Link.ask("term_open", { computer: root.computer, id: root.session, started: root.started, cols: term.cols, rows: term.rows })
    }
    onShownChanged: if (shown && !root.opened) settle.restart()
    // The size while the keyboard or the page is moving is nobody's size.
    Timer {
        id: settle; interval: 120
        onTriggered: root.opened ? Link.ask("term_size", { cols: term.cols, rows: term.rows }) : root.shown ? root.open() : undefined
    }
    Connections {
        target: Link
        function onCopied(text) { clip.text = text; clip.selectAll(); clip.copy(); clip.text = ""; root.say("Copied what is on the screen.") }
    }
    TextEdit { id: clip; visible: false; textFormat: TextEdit.PlainText }

    middle: [
        Rectangle {
            id: ground
            anchors { fill: parent; bottomMargin: root.theme.px(8) }
            color: Theme.surfaceBase
            TermView {
                id: term
                anchors { fill: parent; margins: root.theme.px(6) }
                size: Prefs.termSize
                onColsChanged: settle.restart()
                onRowsChanged: settle.restart()
            }
            // Where typing lands. Text comes whole from the on-screen keyboard;
            // everything with a name or a modifier comes as a key.
            TextInput {
                id: typing
                width: 1; height: 1; opacity: 0
                cursorDelegate: Item {}         // the usual one blinks, unseen, and draws a frame each time
                inputMethodHints: Qt.ImhLatinOnly | Qt.ImhMultiLine | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                Accessible.name: "Terminal"
                onTextChanged: if (text !== "") { const t = text; text = ""; Link.ask("term_text", { text: t }) }
                Keys.onShortcutOverride: e => { if (!(e.modifiers === Qt.AltModifier && e.key === Qt.Key_Left)) e.accepted = true }
                Keys.onPressed: e => {
                    const name = Format.keyName(e.key, Qt)
                    const mods = Format.modBits(e.modifiers, Qt)
                    if (name !== "") Link.ask("term_key", { key: name, mods: mods })
                    else if (mods & 6) {
                        const c = Format.keyLetter(e.key, (mods & 1) !== 0)
                        if (c === "") return
                        Link.ask("term_text", { text: c, mods: mods & 6 })
                    } else return
                    e.accepted = true
                }
            }
            PinchHandler {
                id: pinch
                target: null
                property real from: 13
                onActiveChanged: from = Prefs.termSize
                onActiveScaleChanged: if (active) Prefs.termSize = Math.max(7, Math.min(24, Math.round(from * activeScale * 2) / 2))
            }
            DragHandler {
                id: drag
                target: null; xAxis.enabled: false
                property real given: 0
                function give(y) {
                    const n = Math.trunc((y - given) / term.cellHeight)
                    if (n !== 0) { given += n * term.cellHeight; Link.ask("term_scroll", { lines: n }) }
                }
                onActiveTranslationChanged: if (active) give(activeTranslation.y)
                onActiveChanged: {
                    coast.stop()
                    if (active) { given = 0; return }
                    // A flick carries on, and slows.
                    const v = centroid.velocity.y
                    if (Math.abs(v) < root.theme.px(400) || Motion.reduced) return
                    given = 0; coast.far = 0
                    coast.to = v * 0.25; coast.restart()
                }
            }
            NumberAnimation { id: coast; property real far: 0; target: ground; property: "coasted"; from: 0; duration: Motion.hero; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
            property real coasted: 0
            onCoastedChanged: if (coast.running) drag.give(coasted)
            TapHandler { onTapped: { coast.stop(); typing.forceActiveFocus(); Qt.inputMethod.show() } }

            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.theme.px(10) }
                visible: root.phase !== "live" || term.frame.back > 0
                width: where.implicitWidth + root.theme.px(32); height: Phone.touch; radius: height / 2; color: Theme.surfaceSelected
                Line {
                    id: where; anchors.centerIn: parent; size: 14; wrapMode: Text.NoWrap
                    text: root.phase === "live" ? "Back to the newest line" : root.phase === "ended" ? (term.frame.message || "It has ended.") : root.phase === "lost" ? "Connection dropped. It opens again by itself" : "Opening…"
                    width: Math.min(implicitWidth, ground.width - root.theme.px(60)); elide: Text.ElideRight
                }
                MouseArea { anchors.fill: parent; onClicked: if (root.phase === "live") Link.ask("term_scroll", { lines: -100000 }) }
            }
        }
    ]
    bar: [
        TouchButton { width: root.theme.px(52); height: width; glyph: "󰌌"; name: "Keyboard"; fill: PhoneLook.pageRaised; onTapped: { typing.forceActiveFocus(); Qt.inputMethod.show() } },
        TouchButton { width: root.theme.px(52); height: width; glyph: "󰆒"; name: "Paste"; fill: PhoneLook.pageRaised; enabled: root.phase === "live"
                      onTapped: { clip.text = ""; clip.paste(); const t = clip.text; clip.text = ""; if (t !== "") Link.ask("term_paste", { text: t }) } },
        TouchButton { width: root.theme.px(52); height: width; glyph: "󰆏"; name: "Copy the screen"; fill: PhoneLook.pageRaised; onTapped: Link.ask("term_copy") },
        TouchButton { width: root.theme.px(52); height: width; label: "A−"; name: "Smaller text"; fill: PhoneLook.pageRaised; onTapped: Prefs.termSize = Math.max(7, Prefs.termSize - 1) },
        TouchButton { width: root.theme.px(52); height: width; label: "A+"; name: "Larger text"; fill: PhoneLook.pageRaised; onTapped: Prefs.termSize = Math.min(24, Prefs.termSize + 1) }
    ]
}
