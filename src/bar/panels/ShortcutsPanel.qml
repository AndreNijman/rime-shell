import QtQuick
import "../"
import "../../"
import "../../components"
import "../../components/controls"

// Every shortcut this session delivers, with a filter (SUPER+/). What is
// listed and when it closes by itself is components/KeySheet.qml.
BarPanel {
    id: root
    panelWidth: root.theme.px(760)
    gap: root.theme.px(14)
    focusItem: filter

    KeySheet { id: sheet; open: root.shown; onOvertaken: if (Popups.cheatSheetOpen) Popups.cheatSheetOpen = false }
    onOpened: { sheet.query = ""; filter.text = ""; list.contentY = 0; sheet.begin() }

    // "SUPER + SHIFT + N" as its keys.
    function keys(combo) {
        return combo.split("+").map(k => k.trim()).filter(k => k !== "")
                    .map(k => k.length > 1 && k === k.toUpperCase() && !/^F\d+$/.test(k) ? k[0] + k.slice(1).toLowerCase() : k)
    }

    BarPart {
        width: root.contentWidth; height: root.theme.px(34)
        BarText {
            id: head
            anchors.verticalCenter: parent.verticalCenter
            k: root.k; text: "Shortcuts"; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold; color: Theme.textPrimary
        }
        Rectangle {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: root.theme.px(260); height: parent.height; radius: root.theme.px(10)
            color: Theme.surfaceRaised
            border.width: filter.activeFocus ? 1 : 0; border.color: Theme.active
            BarIcon { id: lens; x: root.theme.px(10); anchors.verticalCenter: parent.verticalCenter; name: "search"; size: root.theme.px(15); color: Theme.textSecondary }
            TextInput {
                id: filter
                objectName: "shortcutsFilter"
                anchors { left: lens.right; leftMargin: root.theme.px(8); right: parent.right; rightMargin: root.theme.px(10); top: parent.top; bottom: parent.bottom }
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.fontUi; font.pixelSize: root.theme.fs(13)
                color: Theme.textPrimary; selectionColor: Theme.active; selectedTextColor: Theme.onAccent
                clip: true; selectByMouse: true; activeFocusOnTab: true
                Accessible.role: Accessible.EditableText
                Accessible.name: "Filter shortcuts"
                onTextEdited: { sheet.query = text; list.contentY = 0 }
                Keys.onPressed: function (event) {
                    InputModality.key(event)
                    const last = Math.max(0, list.contentHeight - list.height), page = list.height * 0.9
                    const to = { [Qt.Key_Down]: list.contentY + root.theme.px(60), [Qt.Key_Up]: list.contentY - root.theme.px(60),
                                 [Qt.Key_PageDown]: list.contentY + page, [Qt.Key_PageUp]: list.contentY - page }[event.key]
                    if (to !== undefined) list.contentY = Math.max(0, Math.min(last, to))
                    else if (event.key === Qt.Key_Escape && filter.text !== "") { filter.text = ""; sheet.query = "" }
                    else return
                    event.accepted = true
                }
                BarText { anchors.fill: parent; visible: filter.text === ""; k: root.k; text: "Filter by name or key"; color: Theme.textTertiary; font.weight: Font.Normal }
            }
        }
    }

    BarPart {
        width: root.contentWidth; height: list.height
        Flickable {
            id: list
            width: parent.width
            // As tall as the whole list, so filtering does not make the card jump about.
            height: Math.min(root.theme.px(520), root.maxHeight - root.pad.top - root.pad.bottom - root.theme.px(48))
            contentHeight: groups.height; clip: true; boundsBehavior: Flickable.StopAtBounds
            Row {
                id: groups
                width: list.width; spacing: root.theme.px(34)
                // Two columns filled evenly, in the groups' order.
                readonly property var halves: {
                    const all = sheet.sections, out = [[], []]
                    let rows = 0, half = all.reduce((n, g) => n + g.rows.length + 2, 0) / 2
                    for (const g of all) { out[rows < half ? 0 : 1].push(g); rows += g.rows.length + 2 }
                    return out
                }
                Repeater {
                    model: groups.halves
                    delegate: Column {
                        id: half
                        required property var modelData
                        width: (groups.width - groups.spacing) / 2
                        spacing: root.theme.px(16)
                        Repeater {
                            model: half.modelData
                            delegate: Column {
                                id: group
                                required property var modelData
                                width: half.width; spacing: root.theme.px(2)
                                BarText { k: root.k; text: group.modelData.name; font.pixelSize: root.theme.fs(12); font.weight: Font.DemiBold; color: Theme.textTertiary; bottomPadding: root.theme.px(4) }
                                Repeater {
                                    model: group.modelData.rows
                                    delegate: Item {
                                        id: line
                                        required property var modelData
                                        width: group.width; height: root.theme.px(30)
                                        Accessible.role: Accessible.StaticText
                                        Accessible.name: line.modelData.label + ", " + line.modelData.combo
                                        BarText {
                                            anchors { left: parent.left; right: chips.left; rightMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
                                            k: root.k; text: line.modelData.label; elide: Text.ElideRight; color: Theme.textPrimary
                                        }
                                        Row {
                                            id: chips
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            spacing: root.theme.px(4)
                                            Repeater {
                                                model: root.keys(line.modelData.combo)
                                                delegate: Rectangle {
                                                    required property string modelData
                                                    width: Math.max(height, key.implicitWidth + root.theme.px(14)); height: root.theme.px(22); radius: root.theme.px(6)
                                                    color: Theme.surfaceHigh
                                                    Text { id: key; anchors.centerIn: parent; text: parent.modelData; font.family: Theme.fontMono; font.pixelSize: root.theme.fs(11); color: Theme.textSecondary }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            BarText {
                visible: sheet.sections.length === 0
                width: list.width; y: list.height / 2 - height; k: root.k; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
                text: sheet.query !== "" ? "No shortcut matches “" + sheet.query + "”" : "No shortcut is bound in this session"
                color: Theme.textTertiary
            }
        }
    }
}
