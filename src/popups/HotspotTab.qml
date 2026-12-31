import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../components"
import "../components/controls"

// HotspotTab — config editor for hotspot SSID/password.
// The actual start/stop toggle lives in QuickSettings tile.
// Config stored in src/user_data/hotspot.json.

Item {
    id: root

    // How tall this tab wants to be — the header block (49) and its content —
    // as WifiTab reports it (UI/UX Phase 17). The panel sized every other tab
    // to a fixed 648 px, most of it empty.
    readonly property real preferredHeight: 49 + mainCol.implicitHeight + 8
    // Set by NetworkPane: the panel has finished opening. Refreshes wait for it
    // (UI/UX Phase 22 — no process starts, no list rebuilt, under the pour).
    property bool settled: false
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes


    property string _ssid:      "RimeShell"
    property string _password:  "changeme1"
    property bool   _showPass:  false
    property bool   _dirty:     false   // unsaved changes

    readonly property string _cfgPath:
        Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/hotspot.json"

    // ── Load ──────────────────────────────────────────────────────────────────
    Process {
        id: loadProc
        command: ["bash", "-c",
            "[ -f '" + root._cfgPath + "' ] || " +
            "(mkdir -p \"$(dirname '" + root._cfgPath + "')\" && " +
            "printf '%s' '{\"ssid\":\"RimeShell\",\"password\":\"changeme1\"}' " +
            "> '" + root._cfgPath + "'); " +
            "cat '" + root._cfgPath + "'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "") return
                try {
                    var o = JSON.parse(text)
                    if (o.ssid)     root._ssid     = o.ssid
                    if (o.password) root._password = o.password
                } catch(e) {}
            }
        }
    }

    // ── Save ──────────────────────────────────────────────────────────────────
    Process {
        id: saveProc; command: []; running: false
        onRunningChanged: if (!running) root._dirty = false
    }

    function _save() {
        var j = JSON.stringify({ ssid: root._ssid, password: root._password })
        saveProc.command = ["bash", "-c",
            "printf '%s' \"$1\" > \"$2\"", "--", j, root._cfgPath]
        saveProc.running = false; saveProc.running = true
    }

    // The Home tile that starts the hotspot watches this file (QuickSettings'
    // hsCfgFile), so a save here reaches it at once (UI/UX Phase 19: it used to
    // read the file only when the Home page was built).

    // Re-read once the panel is up, not under its open (UI/UX Phase 22).
    onSettledChanged: if (root.settled && Popups.networkOpen && root.visible) loadProc.running = true

    Component.onCompleted: loadProc.running = true

    // ── Layout ────────────────────────────────────────────────────────────────
    // The same grammar as the other three panes (UI/UX roadmap v3 Phase 17): no
    // box round the note or the form (it was a tinted bordered banner over a
    // bordered card), one label for the state (the header had a dot and a
    // coloured word), fields in CfgTextField's treatment, and Save in the one
    // action style (it was an accent pill with a border, centred under the form).
    Column {
        anchors.fill: parent; spacing: 0

        // Header
        Item {
            width: parent.width; height: 40
            Text {
                id: hsTitle
                anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
                text: "Hotspot"
                font.pixelSize: theme.fs(15); font.weight: Font.Bold; color: Theme.text
            }
            Text {
                anchors { left: hsTitle.right; leftMargin: theme.spaceM; verticalCenter: parent.verticalCenter }
                text: ShellState.hotspot ? "Active" : "Inactive"
                font.pixelSize: theme.typeCaption; font.weight: Font.Medium
                color: ShellState.hotspot ? Theme.accentText : Theme.textTertiary
                Behavior on color { MotionColor { role: "state" } }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) }
        Item { width: parent.width; height: 8 }

        Flickable {
            width: parent.width; height: parent.height - 49
            contentWidth: width; contentHeight: mainCol.implicitHeight + 8
            clip: true; boundsBehavior: Flickable.StopAtBounds

            Column {
                id: mainCol; width: parent.width - 2; x: 1; spacing: 12

                // What the pane does not do, said once, in the caption role.
                Column {
                    width: parent.width; spacing: 4
                    Text { width: parent.width; text: "󰋽  Turn the hotspot on from Quick Settings."; font.pixelSize: theme.typeBodySmall; color: Theme.textSecondary; wrapMode: Text.WordWrap }
                    Text { width: parent.width; text: "Needs an ethernet connection. Shares the Wi-Fi channel of your current connection."; font.pixelSize: theme.typeCaption; color: Theme.textTertiary; wrapMode: Text.WordWrap; lineHeight: 1.3 }
                }

                SectionLabel { text: "CREDENTIALS" }

                // SSID
                Item {
                    width: parent.width; height: theme.controlStandard
                    Text { anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    text: "Name"; font.pixelSize: theme.typeBodySmall; color: Theme.textSecondary; width: 72 }
                    Rectangle {
                        anchors { left: parent.left; leftMargin: 76; right: parent.right; verticalCenter: parent.verticalCenter }
                        height: theme.controlStandard; radius: theme.radiusS
                        color: Theme.surfaceHigh
                        border.width: 1
                        border.color: ssidInput.activeFocus ? Theme.accentText : ssidHov.hovered ? Theme.outlineStrong : Theme.outlineSoft
                        Behavior on border.color { MotionColor { role: "state" } }
                        HoverHandler { id: ssidHov; cursorShape: Qt.IBeamCursor }
                        TextInput {
                            id: ssidInput; anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            activeFocusOnTab: true   // a plain TextInput is no Tab stop (UI/UX Phase 21)
                            Accessible.name: "Hotspot name"
                            verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.pixelSize: theme.typeBody
                            selectionColor: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.35)
                            clip: true; maximumLength: 32
                            text: root._ssid
                            // textEdited, not textChanged: loading the saved file changes the
                            // text too, and marked a form nobody had touched as unsaved —
                            // Save showed on every open.
                            onTextEdited: { root._ssid = text; root._dirty = true }
                        }
                    }
                }

                // Password
                Item {
                    width: parent.width; height: theme.controlStandard
                    Text { anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    text: "Password"; font.pixelSize: theme.typeBodySmall; color: Theme.textSecondary; width: 72 }
                    Rectangle {
                        anchors { left: parent.left; leftMargin: 76; right: eyeBtn.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        height: theme.controlStandard; radius: theme.radiusS
                        color: Theme.surfaceHigh
                        border.width: 1
                        border.color: passInput.activeFocus ? Theme.accentText : passHov.hovered ? Theme.outlineStrong : Theme.outlineSoft
                        Behavior on border.color { MotionColor { role: "state" } }
                        HoverHandler { id: passHov; cursorShape: Qt.IBeamCursor }
                        TextInput {
                            id: passInput; anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            activeFocusOnTab: true
                            Accessible.name: "Hotspot password"
                            verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.pixelSize: theme.typeBody
                            selectionColor: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.35)
                            inputMethodHints: Qt.ImhSensitiveData
                            echoMode: root._showPass ? TextInput.Normal : TextInput.Password
                            clip: true; maximumLength: 63
                            text: root._password
                            onTextEdited: { root._password = text; root._dirty = true }
                        }
                    }
                    // Real buttons (UI/UX roadmap v3 Phase 21): they were pointer-only.
                    RimePressable {
                        id: eyeBtn; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: theme.controlStandard; height: theme.controlStandard; radius: theme.radiusS; hitMargin: 2
                        focusOnPress: false
                        Accessible.name: root._showPass ? "Hide password" : "Show password"
                        onActivated: root._showPass = !root._showPass
                        Rectangle { anchors.fill: parent; radius: parent.radius; color: eyeBtn.stateLayer() }
                        Text { anchors.centerIn: parent; text: root._showPass ? "" : ""; font.pixelSize: theme.fs(13); color: root._showPass ? Theme.accentText : Theme.iconDefault }
                        RimeFocusRing { target: eyeBtn }
                    }
                }

                // Save — only while there is something to save. On the form's
                // trailing edge, under the fields it saves.
                Item {
                    width: parent.width; height: saveBtn.visible ? theme.controlStandard : 0
                    RimePressable {
                        id: saveBtn
                        visible: root._dirty
                        anchors.right: parent.right
                        width: saveLbl.implicitWidth + 24; height: theme.controlStandard; radius: theme.radiusS; hitMargin: 2
                        Accessible.name: "Save hotspot settings"
                        // The button goes once saved; the keys go back to the name field.
                        onActivated: { root._save(); ssidInput.forceActiveFocus() }
                        Rectangle { anchors.fill: parent; radius: parent.radius; color: saveBtn.tint(Theme.surfaceHigh); Behavior on color { MotionColor {} } }
                        Text { id: saveLbl; anchors.centerIn: parent; text: "Save"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                        RimeFocusRing { target: saveBtn }
                    }
                }

                Item { width: parent.width; height: 4 }
            }
        }
    }
}
