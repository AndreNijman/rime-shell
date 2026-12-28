import QtQuick
import "../"
import "lists.js" as Lists

// Every app, by name, the four used most before them. What the search field
// (SearchField.qml, under all of it) finds stacks up from the field, so the best
// match is nearest the thumb. Pulled down past its top, the list goes.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    required property SearchField search
    readonly property bool searching: root.search.term !== ""
    readonly property var found: root.searching ? MobileApps.find(root.search.text).slice(0, 12) : []
    readonly property real floor: root.search.anchors.bottomMargin + root.search.height     // of the field, from below

    // What is suggested changes while the list is out of sight, and is only laid
    // out once it is seen: without this the list would open below its top.
    onVisibleChanged: if (visible) { grid.forceLayout(); grid.positionViewAtBeginning() }
    Connections {
        target: MobileState
        function onDrawerChanged() { if (MobileState.drawer === 0) grid.positionViewAtBeginning() }
    }
    Connections {
        target: root.search
        function onAccepted() { if (root.found.length > 0) MobileState.launch(root.found[0]) }
    }

    component Heading: Text {
        x: root.theme.px(PhoneLook.margin) - grid.x
        height: root.theme.px(34); verticalAlignment: Text.AlignVCenter
        color: PhoneLook.second
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.plain); font.weight: Font.DemiBold
    }
    // What scrolls under the clock, or under the search field, fades into the page.
    component Fade: Rectangle {
        property bool above: false
        width: parent.width; z: 1
        gradient: Gradient {
            GradientStop { position: above ? 0 : 1; color: PhoneLook.backdrop }
            GradientStop { position: above ? 1 : 0; color: Qt.alpha(PhoneLook.backdrop, 0) }
        }
    }

    GridView {
        id: grid
        visible: !root.searching
        anchors { top: parent.top; topMargin: Phone.statusHeight; bottom: parent.bottom; bottomMargin: root.floor - root.theme.px(24) }
        x: root.theme.px(PhoneLook.margin + 31) - cellWidth / 2
        width: 4 * cellWidth + 1
        clip: true
        cellWidth: (root.width - root.theme.px(PhoneLook.margin + 38 + 62)) / 3; cellHeight: root.theme.px(103)
        model: MobileApps.all
        header: Column {
            width: grid.width
            topPadding: root.theme.px(14)
            visible: MobileApps.likely.length > 0
            height: visible ? implicitHeight : root.theme.px(14)
            Heading { text: "Suggested" }
            Row {
                height: root.theme.px(103)
                Repeater { model: MobileApps.likely; AppTile { required property var modelData; entry: modelData; width: grid.cellWidth } }
            }
            Heading { text: "All apps" }
        }
        footer: Item { width: 1; height: root.theme.px(28) }
        delegate: AppTile { required property var modelData; entry: modelData; width: grid.cellWidth }
        cacheBuffer: root.theme.px(400)
        boundsBehavior: Flickable.DragOverBounds
        // Pulled past its top by a finger's width, the list goes.
        onDragEnded: if (contentY - originY < -root.theme.px(48)) MobileState.setDrawer(false)
    }
    Fade { visible: grid.visible && !grid.atYBeginning; above: true; y: Phone.statusHeight; height: root.theme.px(24) }
    Fade { visible: grid.visible && !grid.atYEnd; anchors { bottom: grid.bottom } height: root.theme.px(44) }

    // A finger down the letters goes through the list as far as it moves.
    Item {
        id: strip
        z: 2
        anchors { right: parent.right; rightMargin: root.theme.px(4); top: parent.top; topMargin: root.theme.px(130)
                  bottom: parent.bottom; bottomMargin: root.floor + root.theme.px(80) }
        width: root.theme.px(28)
        visible: !root.searching && MobileApps.letters.length > 5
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
                text: modelData.letter; color: strip.on === index ? PhoneLook.ink : PhoneLook.second
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.tag); font.weight: strip.on === index ? Font.ExtraBold : Font.DemiBold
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
            width: root.theme.px(64); height: width; radius: width / 2; color: PhoneLook.lit
            Text { anchors.centerIn: parent; text: strip.on >= 0 && MobileApps.letters[strip.on] ? MobileApps.letters[strip.on].letter : ""; color: PhoneLook.litInk
                   font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.big); font.weight: Font.Bold }
        }
    }

    // The best one is large, and what Enter opens.
    ListView {
        id: hits
        visible: root.searching
        anchors { left: parent.left; right: parent.right; leftMargin: root.theme.px(PhoneLook.margin); rightMargin: root.theme.px(PhoneLook.margin)
                  top: parent.top; topMargin: Phone.statusHeight; bottom: parent.bottom; bottomMargin: root.floor + root.theme.px(12) }
        verticalLayoutDirection: ListView.BottomToTop
        clip: true
        model: root.found
        delegate: Item {
            id: hit
            required property var modelData
            required property int index
            readonly property bool best: hit.index === 0
            width: hits.width; height: root.theme.px(hit.best ? 92 : 62)
            Accessible.role: Accessible.Button
            Accessible.name: hit.modelData.name
            Accessible.onPressAction: hit.open()
            function open() { const at = icon.mapToItem(null, 0, 0); MobileState.launch(hit.modelData, Qt.rect(at.x, at.y, icon.width, icon.height)) }
            Rectangle {
                anchors { fill: parent; topMargin: hit.best ? root.theme.px(6) : 0 }
                radius: root.theme.px(PhoneLook.corner.hit); color: PhoneLook.surface
                visible: hit.best || press.pressed
            }
            AppIcon {
                id: icon
                x: root.theme.px(hit.best ? 8 : 17); y: (parent.height - height) / 2 + root.theme.px(hit.best ? 3 : 0)
                width: root.theme.px(hit.best ? 62 : 44); height: width; entry: hit.modelData
            }
            Text {
                anchors { left: parent.left; leftMargin: root.theme.px(83); right: parent.right; rightMargin: root.theme.px(14); verticalCenter: icon.verticalCenter }
                text: hit.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight
                color: PhoneLook.ink; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(hit.best ? PhoneLook.text.title : PhoneLook.text.row); font.weight: Font.DemiBold
            }
            MouseArea {
                id: press
                anchors.fill: parent
                pressAndHoldInterval: 450
                onClicked: hit.open()
                onPressAndHold: { Haptics.play("click"); MobileState.openSheet("app", hit.modelData) }
            }
        }
    }
    TouchButton {
        id: elsewhere
        visible: root.searching && root.found.length === 0 && MobileState.store !== null
        anchors { bottom: parent.bottom; bottomMargin: root.floor + root.theme.px(16); horizontalCenter: parent.horizontalCenter }
        fill: PhoneLook.surface; ink: PhoneLook.ink; label: "Look for it in Apps"
        onTapped: MobileState.openStore(["search", root.search.term])
    }
    Text {
        visible: root.searching && root.found.length === 0
        anchors { bottom: elsewhere.visible ? elsewhere.top : parent.bottom; bottomMargin: elsewhere.visible ? root.theme.px(16) : root.floor + root.theme.px(40); horizontalCenter: parent.horizontalCenter }
        text: "No app is called that"; color: PhoneLook.second
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.plain)
    }
}
