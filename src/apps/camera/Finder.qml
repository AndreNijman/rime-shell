import QtQuick
import Rime.Camera
import "../../"
import "../../mobile"
import "../kit"
import "camera.js" as Cam

// The live picture. A touch looks there, and a finger that then goes up or down
// makes it lighter or darker; a longer touch holds light and focus; two fingers
// zoom; sideways goes to the next way of taking pictures.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var camera: null
    property bool grid: false
    property bool counts: false         // the histogram
    property alias zebra: view.zebra
    property alias peaking: view.peaking
    property alias view: view
    property int turn: 0
    property real covered: 0            // of its foot, by the looks
    signal sideways(int by)
    signal mic()

    readonly property bool film: root.camera.mode === "video"
    function blink() { if (!Motion.reduced) dark.restart() }

    Rectangle { anchors.fill: parent; color: PhoneLook.pageRaised }
    CameraView { id: view; anchors.fill: parent; camera: root.camera; visible: root.camera.ready }

    Item {
        anchors.fill: parent; visible: root.grid && root.camera.ready
        component Rule: Rectangle { color: Qt.alpha(PhoneLook.overPicture, 0.45) }
        Rule { x: parent.width / 3; width: 1; height: parent.height }
        Rule { x: parent.width * 2 / 3; width: 1; height: parent.height }
        Rule { y: parent.height / 3; height: 1; width: parent.width }
        Rule { y: parent.height * 2 / 3; height: 1; width: parent.width }
    }
    Rectangle {
        id: shade
        anchors.fill: parent; color: PhoneLook.veil; opacity: 0; visible: opacity > 0
        SequentialAnimation { id: dark; NumberAnimation { target: shade; property: "opacity"; to: 1; duration: Motion.micro } NumberAnimation { target: shade; property: "opacity"; to: 0; duration: Motion.fadeOut } }
    }

    // ── Where it was asked to look ──────────────────────────────────────────
    property real _ev0: 0
    function look(x, y, hold) {
        spot.x = x - spot.width / 2; spot.y = y - spot.height / 2
        root.camera.ev = 0
        root.camera.lookAt(x / root.width, y / root.height)
        spot.at = true
        if (!Motion.reduced) land.restart()
        wait.restart()
        if (hold) { Haptics.play("click"); later.restart() }
    }
    function around() { root.camera.locked = false; root.camera.ev = 0; root.camera.lookAround(); spot.at = false }
    // Held once it has found what it was sent to look at.
    Timer { id: later; interval: 900; onTriggered: root.camera.locked = true }
    Timer { id: wait; interval: 4000; onTriggered: if (!root.camera.locked && !lift.active) spot.quiet = true }
    Connections { target: root.camera; function onTold() { if (spot.at && !root.camera.now.held && !root.camera.locked && !wait.running) spot.at = false } }
    Item {
        id: spot
        property bool at: false
        property bool quiet: false
        onAtChanged: spot.quiet = false
        onXChanged: spot.quiet = false
        width: root.theme.px(76); height: width
        visible: opacity > 0; opacity: !spot.at || !root.camera.ready ? 0 : spot.quiet ? 0.45 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.state } }
        Soft { id: land; target: spot; property: "scale"; from: 1.25; to: 1; duration: Motion.softSwitch }
        Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border { width: root.theme.px(2); color: PhoneLook.overPicture } }
        // How much lighter or darker, beside it, on the side that has room.
        Item {
            readonly property bool before: spot.x + spot.width + root.theme.px(44) > root.width
            x: before ? -root.theme.px(36) : spot.width + root.theme.px(8); width: root.theme.px(28); height: root.theme.px(120); y: (spot.height - height) / 2
            visible: !root.camera.locked && !spot.quiet
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: root.theme.px(2); height: parent.height; radius: 1; color: Qt.alpha(PhoneLook.overPicture, 0.6) }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; width: parent.width; height: width; radius: width / 2; color: PhoneLook.page
                y: (parent.height - height) * (0.5 - root.camera.ev / 6)
                Symbol { anchors.centerIn: parent; glyph: "sun"; size: 18 }
            }
        }
    }

    // ── Fingers ─────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        enabled: root.camera.ready
        TapHandler {
            longPressThreshold: 0.45
            onTapped: p => { if (root.camera.locked) root.around(); else root.look(p.position.x, p.position.y, false) }
            onLongPressed: root.look(point.position.x, point.position.y, true)
        }
        PinchHandler {
            id: pinch
            target: null
            property real _from: 1
            onActiveChanged: if (active) _from = root.camera.zoom
            onActiveScaleChanged: if (active) root.zoom(_from * activeScale)
        }
        DragHandler {
            id: lift
            target: null; maximumPointCount: 1
            // Once it is one way it is not the other.
            property string way: ""
            // From where the finger came down: activeTranslation leaves out the way to its first picture, which on a busy
            // phone is most of a quick swipe, and it is nothing again by the time it ends.
            property real far: 0
            function follow() {
                const x = centroid.scenePosition.x - centroid.scenePressPosition.x, y = centroid.scenePosition.y - centroid.scenePressPosition.y
                far = x
                if (way === "" && Math.hypot(x, y) > root.theme.px(4)) way = Math.abs(x) > Math.abs(y) ? "x" : spot.at ? "y" : "-"
            }
            onActiveChanged: {
                if (active) { way = ""; far = 0; root._ev0 = root.camera.ev; follow(); return }
                if (way === "x" && Math.abs(far) > root.theme.px(50)) root.sideways(far < 0 ? 1 : -1)
                else if (way === "y") wait.restart()
            }
            onActiveTranslationChanged: {
                if (!active) return
                follow()
                if (way === "y") root.camera.ev = Math.max(-3, Math.min(3, root._ev0 - activeTranslation.y / root.theme.px(40)))
            }
        }
    }
    function zoom(z) {
        const c = root.camera
        // While a film is made it keeps its camera.
        const low = c.front || (c.filming && c.zoom >= 0.999) ? 1 : 0.4, high = c.filming && c.zoom < 0.999 ? 0.99 : 10
        c.zoom = Math.max(low, Math.min(high, z))
    }

    Rectangle { visible: root.covered > 0; anchors.bottom: parent.bottom; width: parent.width; height: root.covered; color: PhoneLook.page }
    Item { width: parent.width; height: parent.height - root.covered; Mask { } }

    // ── On the picture ──────────────────────────────────────────────────────
    Row {
        anchors { top: parent.top; topMargin: root.theme.px(PhoneLook.edge); horizontalCenter: parent.horizontalCenter }
        spacing: root.theme.px(PhoneLook.tight)
        Rectangle {
            visible: root.camera.locked; width: held.width + 2 * root.theme.px(14); height: root.theme.px(40); radius: height / 2; color: PhoneLook.pageRaised
            Row { id: held; anchors.centerIn: parent; spacing: root.theme.px(PhoneLook.tight)
                Symbol { glyph: "lock"; size: 18; anchors.verticalCenter: parent.verticalCenter }
                Line { text: "Held"; size: PhoneLook.text.small; weight: 600; anchors.verticalCenter: parent.verticalCenter } }
            MouseArea { anchors.fill: parent; onClicked: root.around() }
            Accessible.role: Accessible.Button; Accessible.name: "Light and focus are held"
        }
        Levels { visible: root.film && root.camera.mic !== "off" && root.camera.ready; camera: root.camera; onTapped: root.mic() }
    }
    Rectangle {
        visible: root.counts && root.camera.ready
        anchors { left: parent.left; top: parent.top; margins: root.theme.px(PhoneLook.edge) }
        width: root.theme.px(108); height: root.theme.px(56); radius: root.theme.px(PhoneLook.corner.inner); color: PhoneLook.page
        Row {
            id: bars
            anchors { fill: parent; margins: root.theme.px(PhoneLook.edge) }
            readonly property var of: root.camera.histogram
            Repeater { model: 40; Rectangle { required property int index; anchors.bottom: parent.bottom; width: bars.width / 40; height: Math.max(1, bars.height * Math.sqrt(bars.of[index] || 0)); color: index > 37 && (bars.of[index] || 0) > 0.02 ? PhoneLook.block : PhoneLook.pageInk } }
        }
    }

    // The zooms, each camera's own among them. The one in use says where it is.
    Rectangle {
        id: zooms
        readonly property var stops: root.camera.front ? [] : Cam.stops(root.camera.lenses)
        readonly property int at: Cam.stop(stops, root.camera.zoom)
        visible: stops.length > 1 && root.camera.ready && root.covered === 0
        anchors { bottom: parent.bottom; bottomMargin: root.theme.px(PhoneLook.edge); horizontalCenter: parent.horizontalCenter }
        width: stops.length * root.theme.px(48) + 2 * root.theme.px(4); height: root.theme.px(48); radius: height / 2; color: PhoneLook.page
        Rectangle {
            x: root.theme.px(4) + zooms.at * root.theme.px(48) + root.theme.px(4); y: root.theme.px(4); width: root.theme.px(40); height: width; radius: width / 2; color: PhoneLook.pageButton
            Behavior on x { enabled: !Motion.reduced; Soft { duration: Motion.softTab } }
        }
        Repeater {
            model: zooms.stops
            Item {
                id: stop
                required property int index
                required property real modelData
                readonly property bool on: index === zooms.at
                x: root.theme.px(4) + index * root.theme.px(48); width: root.theme.px(48); height: zooms.height
                Line { anchors.centerIn: parent; rotation: -root.turn; text: stop.on ? Cam.zoom(root.camera.zoom) + "×" : Cam.zoom(stop.modelData); size: PhoneLook.text.label; weight: 600; color: stop.on ? PhoneLook.pageButtonInk : PhoneLook.pageInk; wrapMode: Text.NoWrap }
                Accessible.role: Accessible.RadioButton; Accessible.name: "Zoom " + Cam.zoom(stop.modelData); Accessible.checked: stop.on
                Accessible.onPressAction: root.zoom(stop.modelData)
                MouseArea { anchors.fill: parent; onClicked: { Haptics.play("tick"); root.zoom(stop.modelData) } }
            }
        }
    }

    Column {
        visible: !root.camera.ready && root.camera.active
        anchors.centerIn: parent; width: parent.width - 2 * root.theme.px(PhoneLook.section); spacing: root.theme.px(PhoneLook.tight)
        Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; visible: root.camera.error !== ""; text: root.camera.error; size: PhoneLook.text.heading }
        Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; visible: root.camera.error !== ""; text: "Another app may be using it. It starts by itself once it is free."; size: PhoneLook.text.small; quiet: true }
    }
}
