import QtQuick
import "../"
import "../components/controls"

// Power menu — vertical list of power action buttons.
//
// Rows (UI/UX roadmap v3 Phase 17, brief §F.6): 40 px, no gaps, the glyph in
// a fixed column so the labels line up — they used to be centred and padded
// with trailing spaces to fake it — and the state layer on hover instead of
// flooding the row with the accent. A destructive row tints toward danger. Each
// row is a RimePressable, so the menu is reachable with Tab and operable with
// Space/Return; it was pointer-only.

Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    spacing: 0
    width: parent.width

    // What there is to choose and what each runs: PowerActions, shared with the
    // new top bar's menu.
    Component.onCompleted: PowerActions.wanted = true

    function activate(entry) {
        // Not on another program's word, behind the lock screen.
        if (LockState.sealed) return
        if (entry.confirm) {
            // Close menu first, then show confirm dialog
            Popups.closeAll()
            Popups.showConfirm(entry.title, entry.message, entry.label2, entry.action)
        } else {
            PowerActions.runDirect(entry.action)
        }
    }

    // A menu on the keyboard (UI/UX roadmap v3 Phase 21): Tab reaches the first
    // row, Up and Down walk the rows and stop at the ends.
    Keys.onPressed: function (event) {
        if (event.key !== Qt.Key_Up && event.key !== Qt.Key_Down) return
        for (let i = 0; i < rows.count; i++) {
            if (!rows.itemAt(i) || !rows.itemAt(i).activeFocus) continue
            const j = Math.max(0, Math.min(rows.count - 1, i + (event.key === Qt.Key_Down ? 1 : -1)))
            rows.itemAt(j).forceActiveFocus()
            event.accepted = true
            return
        }
    }

    Repeater {
        id: rows
        model: PowerActions.visibleActions

        delegate: RimePressable {
            id: row
            required property var modelData
            width:  root.width
            height: theme.rowHeight
            radius: theme.radiusM
            Accessible.name: row.modelData.label
            onActivated: root.activate(row.modelData)

            readonly property color _fg: row.modelData.danger && (row.hovered || row.pressed)
                                         ? Theme.danger : Theme.textPrimary

            Rectangle {
                anchors.fill: parent
                radius: row.radius
                color: row.modelData.danger && (row.hovered || row.pressed)
                       ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, row.pressed ? 0.20 : 0.14)
                       : row.stateLayer()
                Behavior on color { MotionColor {} }
            }

            // The glyph in a 20 px column, the label after it.
            Text {
                id: glyph
                x: theme.px(12)
                width: theme.px(20)
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text:           row.modelData.icon
                font.family:    Theme.fontIcon
                font.pixelSize: theme.typeIcon
                color:          row.modelData.danger && (row.hovered || row.pressed) ? Theme.danger : Theme.iconDefault
                Behavior on color { MotionColor {} }
            }
            Text {
                anchors.left: glyph.right
                anchors.leftMargin: theme.px(10)
                anchors.verticalCenter: parent.verticalCenter
                text:           row.modelData.label
                font.pixelSize: theme.typeBody
                color:          row._fg
                Behavior on color { MotionColor {} }
            }
            RimeFocusRing { target: row }
        }
    }
}
