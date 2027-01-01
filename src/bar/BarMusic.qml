import QtQuick
import Quickshell.Widgets
import "../"
import "../services"
import "state"

// The music beside the clock: the cover, the title, and four bars that move
// with the sound (cava, as in the classic bar: only while they are seen).
BarButton {
    id: root
    objectName: "barMusic"
    property bool seen: true
    property bool copy: false            // drawn a second time, on a message's black
    // What it last played stays while its plate closes. Another title waits
    // until the one before has faded (BarPlates: `up`, `changing`).
    property real up: 0
    property bool changing: false
    onUpChanged: if (root.changing && root.up < 0.02) { root._put(); settled.restart() }
    Timer { id: settled; interval: 40; onTriggered: root.changing = false }     // the row has its new width by then
    property string title: ""
    property string art: ""
    property string by: ""
    function take() {
        const p = BarActivity.player
        if (!p) return
        if (root.up >= 0.02 && root.title !== (p.trackTitle || p.identity || "Music")) { root.changing = true; return }
        root._put()
    }
    function _put() {
        const p = BarActivity.player
        if (!p) return
        root.title = p.trackTitle || p.identity || "Music"
        root.art = p.trackArtUrl || ""
        root.by = p.trackArtist || ""
    }
    Component.onCompleted: root.take()
    Connections { target: BarActivity; function onPlayerChanged() { root.take() } }
    Connections {
        target: BarActivity.player
        function onPostTrackChanged() { root.take() }
        function onTrackTitleChanged() { root.take() }
        function onTrackArtUrlChanged() { root.take() }
        function onTrackArtistChanged() { root.take() }
    }

    gap: root.theme.px(9)
    pad: 0
    label: (BarActivity.playing ? "Playing " : "Paused, ") + root.title + (root.by !== "" ? " by " + root.by : "") + ". Open the player"
    tip: root.title + (root.by !== "" ? ", " + root.by : "")

    ClippingRectangle {
        objectName: "barCover"
        anchors.verticalCenter: parent.verticalCenter
        width: root.theme.px(20); height: width; radius: root.theme.px(5)
        color: Theme.surfaceHigh
        BarIcon { anchors.centerIn: parent; name: "music"; size: root.theme.px(13); color: Theme.textSecondary; visible: root.art === "" || cover.status === Image.Error }
        Image {
            id: cover
            anchors.fill: parent
            source: root.art
            sourceSize: Qt.size(root.theme.px(20) * 2, root.theme.px(20) * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
        }
    }
    BarText {
        objectName: "barTitle"
        k: root.theme.scale
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.theme.px(150))
        elide: Text.ElideRight
        text: root.title
        color: root.ink
    }
    Row {
        id: bars
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.theme.px(2)
        Binding { when: !root.copy; target: CavaService; property: "centerWants"; value: root.seen && root.visible && BarActivity.playing }
        Repeater {
            model: 4
            Item {
                id: bar
                required property int index
                width: root.theme.px(2.5); height: root.theme.px(14)
                // A quarter of the sound each; still while it is quiet.
                readonly property real level: {
                    if (!CavaService.wanted) return BarActivity.playing ? [0.4, 0.9, 0.6, 0.75][bar.index] : 0
                    const b = CavaService.bars, n = Math.floor(b.length / 4)
                    let top = 0
                    for (let i = bar.index * n; i < (bar.index + 1) * n; i++) top = Math.max(top, b[i] || 0)
                    return top / 100
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width; radius: width / 2
                    height: Math.max(root.theme.px(3), Math.min(1, bar.level) * parent.height)
                    color: root.plain ? Theme.active : root.ink
                }
            }
        }
    }
}
