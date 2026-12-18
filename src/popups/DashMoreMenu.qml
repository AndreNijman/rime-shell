import QtQuick
import "../"
import "../components"
import "../components/controls"

// ─────────────────────────────────────────────────────────────────────────────
// DashMoreMenu — under Declutter shell, the Dashboard's More slot opens this:
// the pages that left the tab bar (DashboardLayout.moreTabs), one row each,
// then the volume and brightness panel (DashboardLayout.moreMenu). A row shows
// its shortcut only when one is bound. Built only while Declutter shell
// is on (DashTabBar's Loader), so the bar without it is the bar as it was.
//
// Keyboard: the first row takes focus when the slot was pressed from the
// keyboard; Up and Down move, Return opens, Escape closes the menu and not
// the Dashboard.
// ─────────────────────────────────────────────────────────────────────────────
Item {
    id: menu

    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }

    property bool open: false
    // Where the More slot is, in this item's coordinates: the panel drops
    // from under its centre.
    property real anchorX: 0
    property real anchorY: 0
    property string currentPage: ""

    signal chosen(string key)
    signal dismissed()

    function show(fromKeyboard) {
        menu.open = true
        if (fromKeyboard) Qt.callLater(function () { if (rows.count > 0) rows.itemAt(0).forceActiveFocus() })
    }
    function hide() { menu.open = false }

    // Anywhere else on the Dashboard closes it, and is not also a click on
    // what is under it.
    MouseArea {
        objectName: "dashMoreCatcher"
        anchors.fill: parent
        visible: menu.open
        onPressed: function (mouse) { mouse.accepted = true; menu.hide(); menu.dismissed() }
    }

    Rectangle {
        id: panel
        objectName: "dashMoreMenu"
        visible: menu.open
        width: menu.theme.px(220)
        height: col.implicitHeight + 2 * menu.theme.px(6)
        x: Math.max(menu.theme.px(4), Math.min(menu.width - width - menu.theme.px(4),
                                               Math.round(menu.anchorX - width / 2)))
        y: menu.anchorY + menu.theme.px(4)
        radius: menu.theme.radiusM
        color: Theme.surfaceHigh
        border.color: Theme.outlineSoft
        border.width: 1
        Accessible.role: Accessible.PopupMenu
        Accessible.name: "More Dashboard pages"

        Elevation { target: panel; level: "popup" }

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: menu.theme.px(6) }
            spacing: menu.theme.px(2)

            Repeater {
                id: rows
                model: DashboardLayout.moreMenu
                delegate: RimePressable {
                    id: rowItem
                    required property var modelData
                    required property int index
                    objectName: modelData.action ? "dashMore-" + modelData.key : ""
                    readonly property string shortcut: KeybindService.shortcutText(modelData.action || ("dashboard-" + modelData.key))
                    readonly property bool current: menu.currentPage === modelData.key
                    width: col.width
                    height: menu.theme.controlComfortable
                    radius: menu.theme.radiusS
                    Accessible.role: Accessible.MenuItem
                    Accessible.name: modelData.label + (shortcut !== "" ? ", " + shortcut : "")
                    onActivated: { menu.hide(); menu.chosen(modelData.key) }

                    Keys.onUpPressed:   if (rowItem.index > 0) rows.itemAt(rowItem.index - 1).forceActiveFocus()
                    Keys.onDownPressed: if (rowItem.index < rows.count - 1) rows.itemAt(rowItem.index + 1).forceActiveFocus()
                    Keys.onEscapePressed: { menu.hide(); menu.dismissed() }

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: rowItem.current ? Theme.surfaceSelected : rowItem.stateLayer()
                    }
                    Text {
                        id: glyph
                        anchors { left: parent.left; leftMargin: menu.theme.px(10); verticalCenter: parent.verticalCenter }
                        text: rowItem.modelData.icon
                        font.pixelSize: menu.theme.fs(15)
                        color: rowItem.current ? Theme.accentText : Theme.iconDefault
                    }
                    Text {
                        anchors { left: glyph.right; leftMargin: menu.theme.px(10); verticalCenter: parent.verticalCenter
                                  right: keyText.left; rightMargin: menu.theme.px(8) }
                        text: rowItem.modelData.label
                        font.pixelSize: menu.theme.typeBody
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                    }
                    Text {
                        id: keyText
                        anchors { right: parent.right; rightMargin: menu.theme.px(10); verticalCenter: parent.verticalCenter }
                        text: rowItem.shortcut
                        font.pixelSize: menu.theme.typeCaption
                        font.family: Theme.fontMono
                        color: Theme.textTertiary
                    }
                    RimeFocusRing { target: rowItem }
                }
            }
        }
    }
}
