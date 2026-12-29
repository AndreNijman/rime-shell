import QtQuick
import Quickshell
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
    readonly property real floor: root.search.above + root.search.height     // of the field, from below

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
        x: root.theme.px(24) - grid.x
        height: root.theme.px(38); verticalAlignment: Text.AlignTop
        color: PhoneLook.pageInk
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.heading); font.weight: Font.DemiBold; font.letterSpacing: -0.02 * root.theme.fs(PhoneLook.text.heading)
    }
    // What scrolls under the clock, or under the search field, fades into the page.
    component Fade: Rectangle {
        property bool above: false
        width: parent.width; z: 1
        gradient: Gradient {
            GradientStop { position: above ? 0 : 1; color: PhoneLook.page }
            GradientStop { position: above ? 1 : 0; color: Qt.alpha(PhoneLook.page, 0) }
        }
    }

    GridView {
        id: grid
        visible: !root.searching
        anchors { top: parent.top; topMargin: Phone.statusHeight; bottom: parent.bottom; bottomMargin: root.floor - root.theme.px(24) }
        x: root.theme.px(24 + 31) - cellWidth / 2
        width: 4 * cellWidth + 1
        clip: true
        cellWidth: (root.width - root.theme.px(24 + 42 + 62)) / 3; cellHeight: root.theme.px(104)
        model: MobileApps.all
        header: Column {
            width: grid.width
            topPadding: root.theme.px(30)
            visible: MobileApps.likely.length > 0
            height: visible ? implicitHeight : root.theme.px(14)
            Heading { text: "Suggested" }
            Row {
                height: root.theme.px(119)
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
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.caption); font.weight: strip.on === index ? Font.DemiBold : Font.Medium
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
                   font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.page); font.weight: Font.DemiBold }
        }
    }

    // The best one is large, and what Enter opens.
    ListView {
        id: hits
        visible: root.searching
        anchors { left: parent.left; right: parent.right; leftMargin: root.theme.px(PhoneLook.edge); rightMargin: root.theme.px(PhoneLook.edge)
                  top: parent.top; topMargin: Phone.statusHeight; bottom: parent.bottom; bottomMargin: root.floor + root.theme.px(12) }
        verticalLayoutDirection: ListView.BottomToTop
        clip: true
        // One that is still found goes to its new place, a new one comes from just above its own.
        model: ScriptModel { values: root.found }
        component Slide: NumberAnimation { property: "y"; duration: Motion.softLift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.soft }
        add: Transition { id: come; Slide { from: come.ViewTransition.destination.y - root.theme.px(14) } }
        move: Transition { Slide {} }
        displaced: Transition { Slide {} }
        delegate: Item {
            id: hit
            required property var modelData
            required property int index
            readonly property bool best: hit.index === 0
            width: hits.width; height: root.theme.px(hit.best ? 100 + 9 : 72 + 9)
            Accessible.role: Accessible.Button
            Accessible.name: hit.modelData.name
            Accessible.onPressAction: hit.open()
            function open() { const at = icon.mapToItem(null, 0, 0); MobileState.launch(hit.modelData, Qt.rect(at.x, at.y, icon.width, icon.height)) }
            Rectangle {
                anchors { fill: parent; topMargin: root.theme.px(9) }
                radius: root.theme.px(hit.best ? PhoneLook.corner.card : PhoneLook.corner.note); color: hit.best ? PhoneLook.block : press.pressed ? PhoneLook.raised : PhoneLook.surface
                AppIcon {
                    id: icon
                    x: root.theme.px(hit.best ? 19 : 14); anchors.verticalCenter: parent.verticalCenter
                    width: root.theme.px(hit.best ? 62 : 44); height: width; entry: hit.modelData
                    ground: hit.best ? PhoneLook.blockInk : PhoneLook.raised
                }
                Text {
                    anchors { left: icon.right; leftMargin: root.theme.px(16); right: parent.right; rightMargin: root.theme.px(PhoneLook.pad); verticalCenter: parent.verticalCenter }
                    text: hit.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight
                    color: hit.best ? PhoneLook.blockInk : PhoneLook.ink; font.family: PhoneLook.font
                    font.pixelSize: root.theme.fs(hit.best ? PhoneLook.text.card : PhoneLook.text.row); font.weight: hit.best ? Font.DemiBold : Font.Medium
                    font.letterSpacing: hit.best ? -0.02 * root.theme.fs(hit.best ? PhoneLook.text.card : PhoneLook.text.row) : 0
                }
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
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small)
    }
}
