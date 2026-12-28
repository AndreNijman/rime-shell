import QtQuick
import "../"
import "lists.js" as Lists

// Every app, by name. The search field is at the bottom, on the keyboard, and
// what it finds stacks up from there, so the best match is nearest the thumb.
// Pulled down from its top, the drawer closes.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme

    Connections {
        target: MobileState
        function onSearchAsked() { field.forceActiveFocus() }
        function onDrawerClosed() { field.focus = false }
        // Once it is out of sight: laying all the apps out again as the finger
        // lets go would hold up the first frame of its way out.
        function onDrawerChanged() { if (MobileState.drawer === 0) { field.text = ""; grid.positionViewAtBeginning() } }
    }

    Rectangle {
        anchors.fill: parent
        anchors.bottomMargin: -radius
        radius: root.theme.px(28)
        color: Theme.surfaceBase
        // Taps between the tiles are not for the home screen underneath.
        MouseArea { anchors.fill: parent }
    }
    Rectangle {
        anchors { top: parent.top; topMargin: root.theme.px(10); horizontalCenter: parent.horizontalCenter }
        width: root.theme.px(36); height: root.theme.px(4); radius: height / 2
        color: Theme.outlineStrong
    }

    Rectangle {
        id: box
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: Phone.edge; rightMargin: Phone.edge
                  bottomMargin: Phone.navHeight + (OskService.open ? OskService.height + root.theme.px(10) : root.theme.px(18)) }
        height: root.theme.px(52); radius: height / 2
        color: Theme.surfaceRaised
        border.width: field.activeFocus ? root.theme.px(2) : 0
        border.color: Theme.active
        Text {
            id: glass
            anchors { left: parent.left; leftMargin: root.theme.px(18); verticalCenter: parent.verticalCenter }
            text: "󰍉"; color: Theme.textSecondary
            font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(20)
        }
        TextInput {
            id: field
            anchors { left: glass.right; leftMargin: root.theme.px(12); right: clear.left; top: parent.top; bottom: parent.bottom }
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: Theme.textPrimary; selectionColor: Theme.active; selectedTextColor: Theme.onAccent
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(16)
            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            Accessible.role: Accessible.EditableText
            Accessible.name: "Search apps"
            onAccepted: if (grid.count > 0) MobileState.launch(grid.model[0])
            // Still, and there only with the keyboard: a blinking one draws twice a second.
            cursorDelegate: Rectangle { width: root.theme.px(2); color: Theme.active; visible: field.activeFocus && OskService.open }
            Keys.onEscapePressed: MobileState.setDrawer(false)
            Text {
                visible: field.text === "" && field.preeditText === ""
                anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                text: "Search apps"; color: Theme.textTertiary; font: field.font
            }
        }
        TouchButton {
            id: clear
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            visible: field.text !== ""
            width: visible ? implicitWidth : 0
            glyph: "󰅖"; name: "Clear"
            onTapped: field.text = ""
        }
    }

    // The ones used most, where the thumb is already.
    Rectangle {
        id: likely
        anchors { bottom: box.top; bottomMargin: visible ? root.theme.px(10) : 0; left: parent.left; right: parent.right
                  leftMargin: root.theme.px(14); rightMargin: root.theme.px(14) }
        visible: !grid.searching && MobileApps.likely.length > 0
        height: visible ? root.theme.px(106) : 0; radius: root.theme.px(24)
        color: Theme.surfaceRaised
        Row {
            anchors { fill: parent; topMargin: root.theme.px(8) }
            Repeater { model: MobileApps.likely; AppTile { required property var modelData; entry: modelData; width: likely.width / 4 } }
        }
    }

    // A finger down the letters goes through the list as far as it moves.
    Item {
        id: strip
        z: 1
        anchors { right: parent.right; rightMargin: root.theme.px(14); top: grid.top; bottom: grid.bottom; topMargin: root.theme.px(8); bottomMargin: root.theme.px(8) }
        width: root.theme.px(28)
        visible: !grid.searching && MobileApps.letters.length > 5
        property int on: -1
        Accessible.role: Accessible.Slider
        Accessible.name: "Letters"
        Repeater {
            model: MobileApps.letters
            Text {
                required property var modelData
                required property int index
                width: strip.width; y: (index + 0.5) * strip.height / MobileApps.letters.length - height / 2
                horizontalAlignment: Text.AlignHCenter
                text: modelData.letter; color: strip.on === index ? Theme.accentText : Theme.textSecondary
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(12); font.weight: strip.on === index ? Font.Bold : Font.DemiBold
            }
        }
        MouseArea {
            anchors { fill: parent; leftMargin: -root.theme.px(12) }
            preventStealing: true
            function go(y) {
                const i = Lists.under(y / height, MobileApps.letters.length)
                if (i === strip.on) return
                strip.on = i
                Haptics.play("tick")
                grid.positionViewAtIndex(MobileApps.letters[i].at, GridView.Beginning)
            }
            onPressed: m => go(m.y)
            onPositionChanged: m => go(m.y)
            onReleased: strip.on = -1
            onCanceled: strip.on = -1
        }
        // Beside the finger, not under it.
        Rectangle {
            visible: strip.on >= 0
            anchors { right: parent.left; rightMargin: root.theme.px(28) }
            y: Math.max(0, (strip.on + 0.5) * strip.height / Math.max(1, MobileApps.letters.length) - height / 2)
            width: root.theme.px(64); height: width; radius: width / 2; color: Theme.active
            Text { anchors.centerIn: parent; text: strip.on >= 0 && MobileApps.letters[strip.on] ? MobileApps.letters[strip.on].letter : ""; color: Theme.onAccent
                   font.family: PhoneLook.font; font.pixelSize: root.theme.fs(30); font.weight: Font.DemiBold }
        }
    }

    GridView {
        id: grid
        anchors { top: parent.top; topMargin: root.theme.px(28); bottom: likely.top; bottomMargin: root.theme.px(10)
                  left: parent.left; right: parent.right; leftMargin: root.theme.px(14); rightMargin: root.theme.px(strip.visible ? 44 : 14) }
        clip: true
        cellWidth: Math.floor(width / 4); cellHeight: root.theme.px(102)
        readonly property bool searching: field.text.trim() !== ""
        verticalLayoutDirection: searching ? GridView.BottomToTop : GridView.TopToBottom
        model: MobileApps.find(field.text)
        delegate: AppTile { required property var modelData; entry: modelData; width: grid.cellWidth }
        cacheBuffer: root.theme.px(400)
        boundsBehavior: Flickable.DragOverBounds
        // Pulled past its top by a finger's width, the drawer goes.
        onDragEnded: if (!searching && contentY - originY < -root.theme.px(48)) MobileState.setDrawer(false)
    }
    TouchButton {
        id: elsewhere
        visible: grid.count === 0 && grid.searching && MobileState.store !== null
        anchors { bottom: box.top; bottomMargin: root.theme.px(16); horizontalCenter: parent.horizontalCenter }
        fill: Theme.surfaceHigh; label: "Look for it in Apps"
        onTapped: MobileState.openStore(["search", field.text.trim()])
    }
    Text {
        visible: grid.count === 0
        anchors { bottom: elsewhere.visible ? elsewhere.top : box.top; bottomMargin: root.theme.px(elsewhere.visible ? 16 : 40); horizontalCenter: parent.horizontalCenter }
        text: "No app is called that"; color: Theme.textSecondary
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(15)
    }
}
