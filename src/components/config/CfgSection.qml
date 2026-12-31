import QtQuick
import "../../"
import "../"

// A titled group of rows. Matches the Keybinds tab's group headers — bare rows,
// no card, so every Config tab reads as one consistent surface.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    property string title: ""
    property bool   first: false
    // Set this rather than `visible` for a section that comes and goes: the
    // new look closes the gap it leaves.
    property bool   shown: true
    // The new look only: a line under the title, and `bare` for a section that
    // brings its own cards (or none).
    property string note:  ""
    property bool   bare:  false
    default property alias content: inner.data

    // ── What a screen reader gets from a settings page, and why it is here ───
    //
    // Measured 2026-09-19 over real AT-SPI, with the shell running on a nested
    // headless labwc and Qt's accessibility factory restored by the round-30
    // shim: the Nexus window published its controls as a FLAT list at one
    // depth, mixing several pages' controls together — Colour's `Rescan` and
    // `tonal-spot` sitting beside Recovery's `Re-check` and `Open`. Nothing in
    // the tree said which page was on screen, and nothing grouped a row with
    // the heading it belongs under.
    //
    // That is not Qt flattening anything. QAccessibleQuickItem::childItems()
    // skips items that are not accessible, so every marked leaf becomes a
    // direct child of the frame — the sections and the scroll views in between
    // simply were not there. Marking the section IS the structure.
    //
    // Grouping rather than a Heading on the title Text: a heading would leave
    // the tree flat and interleave labels, where a group makes "these rows
    // belong to Factory reset" a fact a reader can navigate and a test can
    // assert. The title is the group's name, so the words are not duplicated.
    //
    // No focus change: this adds no activeFocusOnTab and no key handling, so
    // the tab order is exactly what it was.
    Accessible.role: Accessible.Grouping
    Accessible.name: root.title

    width:   parent ? parent.width : 0
    spacing: SettingsLook.on ? 0 : 2

    property bool _ready: false
    Component.onCompleted: root._ready = true
    property real _amount: root.shown ? 1 : 0
    Behavior on _amount {
        enabled: root._ready && SettingsLook.on && SettingsLook.settled && Motion.spatial(1000) > 0
        NumberAnimation {
            duration: root.shown ? SettingsLook.foldOpen : SettingsLook.foldClose
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown ? SettingsLook.glide : Motion.standard
        }
    }
    visible: root._amount > 0
    opacity: SettingsLook.on ? root._amount : 1

    // The shared section label (UI/UX Phase 17): it was 9 px bold accent at
    // .55 in Title case — 2.37:1 on the light sheet.
    Item {
        width:  parent.width
        height: SettingsLook.on ? root.title === "" ? 0 : Math.round((head.implicitHeight + theme.px(2)) * root._amount)
                                : root.first ? 18 : 30
        clip: SettingsLook.on && root._amount < 1
        Column {
            id: head
            visible: SettingsLook.on && root.title !== ""
            x: theme.px(2)
            width: parent.width - 2 * x
            topPadding: theme.px(6)
            Text {
                width: parent.width
                height: theme.px(24)
                text: root.title
                font.family: Theme.fontUi
                font.pixelSize: theme.fs(13)
                font.weight: Font.DemiBold
                color: Theme.textPrimary
                elide: Text.ElideRight
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }
            Text {
                visible: text !== ""
                width: Math.min(parent.width, theme.px(660))
                text: root.note
                bottomPadding: theme.px(8)
                font.family: Theme.fontUi
                font.pixelSize: theme.fs(13)
                color: SettingsLook.dim
                wrapMode: Text.WordWrap
            }
        }
        SectionLabel {
            visible: !SettingsLook.on
            anchors.bottom:       parent.bottom
            anchors.bottomMargin: 6
            width:                parent.width
            text:                 root.title
        }
    }

    // In the new look the rows sit in a card and are inset from its edge; the
    // room under the card is the section's, so a hidden section takes none.
    Item {
        width:  parent.width
        height: SettingsLook.on
            ? Math.round((inner.implicitHeight + theme.px(root.bare && inner.implicitHeight === 0 ? 0 : 22)) * root._amount)
            : inner.implicitHeight
        clip:   SettingsLook.on && root._amount < 1

        Rectangle {
            visible: SettingsLook.on && !root.bare && inner.implicitHeight > 0
            width:  parent.width
            height: inner.implicitHeight
            radius: theme.px(14)
            color:  SettingsLook.card
        }
        Column {
            id: inner
            anchors.left:       parent.left
            anchors.right:      parent.right
            anchors.leftMargin:  SettingsLook.on && !root.bare ? theme.px(16) : 0
            anchors.rightMargin: anchors.leftMargin
            spacing: SettingsLook.on ? 0 : 2
        }
    }
}
