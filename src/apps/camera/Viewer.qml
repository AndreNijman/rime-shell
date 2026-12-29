import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "../../mobile"
import "../kit"
import "camera.js" as Cam

// What was taken, the newest first. Pulling a picture down goes back to the
// camera, two fingers or a double tap look closer.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var files: null            // the app's list of the folder
    property var posters: null
    property bool open: false
    readonly property bool moving: slide.running
    signal say(string words)
    onOpenChanged: { if (open) { list.currentIndex = 0; list.positionViewAtBeginning() } slide.run(open ? 1 : 0) }
    visible: slide.value > 0.002
    enabled: root.open
    Glide { id: slide; role: "release" }

    Rectangle { anchors.fill: parent; color: PhoneLook.page; opacity: Math.min(1, slide.value * 1.5) }
    Item {
        id: page
        width: parent.width; height: parent.height; y: (1 - slide.value) * root.height
        ListView {
            id: list
            anchors { fill: parent; topMargin: root.theme.px(64); bottomMargin: root.theme.px(84) }
            orientation: ListView.Horizontal; snapMode: ListView.SnapOneItem; highlightRangeMode: ListView.StrictlyEnforceRange; highlightMoveDuration: 0
            boundsBehavior: Flickable.StopAtBounds; cacheBuffer: width
            spacing: root.theme.px(PhoneLook.edge)
            interactive: !currentItem || currentItem.near <= 1.01
            model: root.visible ? root.files : null
            delegate: Item {
                id: one
                required property int index
                required property string fileName
                required property url fileUrl
                readonly property bool film: Cam.film(one.fileName)
                readonly property alias near: zoom.near
                width: list.width; height: list.height; clip: near > 1.01
                ListView.onIsCurrentItemChanged: if (!ListView.isCurrentItem) zoom.back()
                Item {
                    id: zoom
                    property real near: 1
                    property real dx: 0
                    property real dy: 0
                    function back() { near = 1; dx = 0; dy = 0 }
                    function keep() { const mx = Math.max(0, (pic.paintedWidth * near - width) / 2), my = Math.max(0, (pic.paintedHeight * near - height) / 2); dx = Math.max(-mx, Math.min(mx, dx)); dy = Math.max(-my, Math.min(my, dy)) }
                    anchors.fill: parent
                    Image {
                        id: pic
                        x: root.theme.px(PhoneLook.edge) + zoom.dx; y: zoom.dy; width: parent.width - 2 * root.theme.px(PhoneLook.edge); height: parent.height; scale: zoom.near
                        fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false; autoTransform: true
                        // As sharp as the screen, and all of it once somebody looks closer.
                        sourceSize: zoom.near > 1.01 && one.ListView.isCurrentItem ? Qt.size(4096, 4096) : Qt.size(1440, 1440); retainWhileLoading: true
                        source: one.film || Cam.strange(one.fileName) ? root.posters.of(one.fileName) : one.fileUrl
                    }
                    Item {
                        visible: zoom.near <= 1.01 && pic.status === Image.Ready
                        anchors.centerIn: pic; width: pic.paintedWidth; height: pic.paintedHeight
                        Mask { }
                    }
                }
                Round {
                    visible: one.film; anchors.centerIn: parent; height: root.theme.px(72); solid: true; glyph: "play"; name: "Play the film"
                    onTapped: Quickshell.execDetached(["xdg-open", one.fileUrl.toString()])
                }
                TapHandler {
                    onDoubleTapped: p => { if (one.film) return; if (zoom.near > 1.01) zoom.back(); else { zoom.near = 3; zoom.dx = (one.width / 2 - p.position.x) * 2; zoom.dy = (one.height / 2 - p.position.y) * 2; zoom.keep() } }
                }
                PinchHandler {
                    target: null; enabled: !one.film
                    property real _from: 1
                    onActiveChanged: if (active) _from = zoom.near; else if (zoom.near < 1.05) zoom.back()
                    onActiveScaleChanged: if (active) { zoom.near = Math.max(1, Math.min(8, _from * activeScale)); zoom.keep() }
                }
                DragHandler {
                    target: null; enabled: zoom.near > 1.01
                    property real _x: 0
                    property real _y: 0
                    onActiveChanged: if (active) { _x = zoom.dx; _y = zoom.dy }
                    onActiveTranslationChanged: if (active) { zoom.dx = _x + activeTranslation.x; zoom.dy = _y + activeTranslation.y; zoom.keep() }
                }
                DragHandler {
                    target: null; enabled: zoom.near <= 1.01; xAxis.enabled: false
                    onActiveTranslationChanged: if (active) slide.hold(Math.min(1, 1 - activeTranslation.y / root.height))
                    onActiveChanged: if (!active) { if (centroid.velocity.y > 600 || slide.value < 0.75 && centroid.velocity.y > -200) root.open = false; else slide.run(1) }
                }
            }
        }
        readonly property var at: list.currentItem
        PillButton { x: root.theme.px(PhoneLook.edge); y: root.theme.px(PhoneLook.tight); width: height; height: root.theme.px(52); outlined: true; glyph: "back"; name: "Back to the camera"; onTapped: root.open = false }
        Line { anchors.horizontalCenter: parent.horizontalCenter; y: root.theme.px(PhoneLook.tight) + (root.theme.px(52) - height) / 2; text: page.at ? Cam.when(page.at.fileName, new Date()) : ""; wrapMode: Text.NoWrap }
        PillButton {
            anchors { right: parent.right; rightMargin: root.theme.px(PhoneLook.edge); bottom: parent.bottom; bottomMargin: root.theme.px(PhoneLook.edge) }
            visible: page.at !== null; enabled: !gone.running; glyph: "bin"; name: "Move to the bin"
            // Its raw photo goes with it. Files' bin has them until it is emptied.
            onTapped: { const f = page.at.fileUrl.toString().replace("file://", ""); gone.command = ["sh", "-c", 'for f; do [ ! -e "$f" ] || gio trash -- "$f" || exit 1; done', "bin", decodeURIComponent(f), Cam.rawOf(decodeURIComponent(f))]; gone.running = true }
        }
        Process { id: gone; onExited: code => { root.say(code === 0 ? "Moved to the bin" : "It couldn't be moved to the bin."); if (code === 0 && root.files.count <= 1) root.open = false } }
    }
}
