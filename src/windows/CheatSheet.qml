import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "../components"
import "../components/controls"

// ─────────────────────────────────────────────────────────────────────────────
// CheatSheet — every shell shortcut on one sheet, SUPER+/ (`cheatsheet-toggle`).
//
// Grouped as Settings → Keybinds groups them (KeybindService.groupedActions),
// with the combination each action has now: the user's binding once
// keybinds.json has loaded, the default before. The field at the top filters
// by name, key or group. Escape clears a filter, then closes; so does a click
// outside the sheet.
//
// Built while open and destroyed on close (shell.qml's LazyLoader): nothing of
// it runs while it is not on screen. It is the same in both modes of Declutter
// shell.
// ─────────────────────────────────────────────────────────────────────────────
PanelWindow {
    id: root

    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForScreen(root.screen) }

    color: "transparent"
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: life.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // In and out as the other modals are; the window outlives `open` by its
    // exit (Popups.cheatSheetMapped keeps shell.qml's loader on until then).
    DialogLifecycle { id: life; name: "cheatsheet"; open: Popups.cheatSheetOpen }
    visible: life.mapped
    Connections {
        target: life
        // Unmapped: let the lifecycle finish its own handlers (the pacing
        // log among them) before the loader destroys this window.
        function onMappedChanged() {
            if (life.mapped) Popups.cheatSheetMapped = true
            else Qt.callLater(() => { if (!Popups.cheatSheetOpen) Popups.cheatSheetMapped = false })
        }
    }
    // Built already open, so `mapped` starts true and never changes into it.
    Component.onCompleted: Popups.cheatSheetMapped = life.mapped
    Component.onDestruction: Popups.cheatSheetMapped = false

    property string query: ""
    function close() { Popups.cheatSheetOpen = false }

    // The rows: one per action with a combination, in its group.
    readonly property var sections: {
        const q = root.query.trim().toLowerCase()
        const out = []
        for (const g of KeybindService.groupedActions) {
            const rows = []
            for (const a of g.actions) {
                const def = KeybindService._defaults[a]
                const combo = KeybindService.shortcutText(a)
                if (combo === "" || !def) continue
                const label = def.label || a
                if (q !== "" && label.toLowerCase().indexOf(q) < 0 && combo.toLowerCase().indexOf(q) < 0
                        && String(g.name).toLowerCase().indexOf(q) < 0)
                    continue
                rows.push({ label: label, combo: combo })
            }
            if (rows.length > 0) out.push({ name: g.name, rows: rows })
        }
        return out
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.35 * life.scrimK()
        MouseArea { anchors.fill: parent; onClicked: root.close() }
    }

    Rectangle {
        id: card
        objectName: "cheatSheet"
        width: Math.min(root.width - root.theme.px(80), root.theme.px(860))
        height: Math.min(root.height - root.theme.px(80), root.theme.px(620))
        anchors.centerIn: parent
        opacity: life.content * life.alpha
        scale: life.cardScale()
        radius: root.theme.radiusXL
        color: Theme.background
        border.color: Theme.outlineSoft
        border.width: 1
        Accessible.role: Accessible.Dialog
        Accessible.name: "Keyboard shortcuts"

        Elevation { target: card; level: "modal" }
        MouseArea { anchors.fill: parent }   // a click on the sheet is not outside it

        Item {
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top
                      margins: root.theme.px(18) }
            height: root.theme.px(36)

            Text {
                id: title
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text: "Keyboard shortcuts"
                color: Theme.textPrimary
                font.pixelSize: root.theme.typePageTitle
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors { left: title.right; leftMargin: root.theme.px(18); right: closeBtn.left
                          rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter }
                height: root.theme.px(32)
                radius: root.theme.radiusM
                color: Theme.surfaceHigh
                border.width: 1
                border.color: filter.activeFocus ? Theme.accentText : Theme.outlineSoft

                TextInput {
                    id: filter
                    objectName: "cheatSheetFilter"
                    anchors { fill: parent; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12) }
                    verticalAlignment: TextInput.AlignVCenter
                    font.pixelSize: root.theme.typeBody
                    color: Theme.textPrimary
                    clip: true
                    focus: true
                    selectByMouse: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Filter shortcuts"
                    onTextEdited: { root.query = text; body.contentY = 0 }
                    Keys.onPressed: function (event) {
                        InputModality.key(event)
                        if (event.key === Qt.Key_Escape) {
                            if (filter.text !== "") { filter.text = ""; root.query = "" }
                            else root.close()
                        } else if (event.key === Qt.Key_Down) {
                            body.contentY = Math.min(Math.max(0, body.contentHeight - body.height), body.contentY + root.theme.px(60))
                        } else if (event.key === Qt.Key_Up) {
                            body.contentY = Math.max(0, body.contentY - root.theme.px(60))
                        } else return
                        event.accepted = true
                    }
                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: filter.text === ""
                        text: "Filter by name or key"
                        font: filter.font
                        color: Theme.textTertiary
                    }
                }
            }

            RimeIconButton {
                id: closeBtn
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                glyph: "󰅖"
                label: "Close shortcuts"
                radius: height / 2
                onActivated: root.close()
            }
        }

        Flickable {
            id: body
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom
                      leftMargin: root.theme.px(18); rightMargin: root.theme.px(18)
                      topMargin: root.theme.px(12); bottomMargin: root.theme.px(14) }
            clip: true
            contentWidth: width
            contentHeight: flow.height
            boundsBehavior: Flickable.StopAtBounds

            Flow {
                id: flow
                width: body.width
                spacing: root.theme.px(18)

                Repeater {
                    model: root.sections
                    delegate: Column {
                        required property var modelData
                        width: (flow.width - flow.spacing) / 2
                        spacing: root.theme.px(2)

                        SectionLabel { width: parent.width; text: modelData.name; bottomPadding: root.theme.px(4) }

                        Repeater {
                            model: modelData.rows
                            delegate: Item {
                                required property var modelData
                                width: parent.width
                                height: root.theme.px(26)
                                Accessible.role: Accessible.StaticText
                                Accessible.name: modelData.label + ", " + modelData.combo
                                Text {
                                    anchors { left: parent.left; right: keys.left; rightMargin: root.theme.px(10)
                                              verticalCenter: parent.verticalCenter }
                                    text: modelData.label
                                    color: Theme.textSecondary
                                    font.pixelSize: root.theme.typeBody
                                    elide: Text.ElideRight
                                }
                                Text {
                                    id: keys
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    text: modelData.combo
                                    color: Theme.textPrimary
                                    font.pixelSize: root.theme.typeCaption
                                    font.family: Theme.fontMono
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            anchors.centerIn: body
            visible: root.sections.length === 0
            text: "No shortcut matches “" + root.query + "”"
            color: Theme.textTertiary
            font.pixelSize: root.theme.typeBody
        }
    }
}
