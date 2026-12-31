import QtQuick
import "../"
import "../state"
import "../../"
import "../../components/controls"
import "../../services"
import "../../services/home"

// The player. Its cover and its title are not drawn here: they come from the
// bar and lie on `coverSlot` and `titleSlot` (DashHomePage.qml).
BarCard {
    id: root
    property bool live: false
    readonly property alias coverSlot: coverSlot
    readonly property alias titleSlot: titleSlot
    readonly property bool   has: source.player !== null
    readonly property bool   playing: source.isPlaying
    readonly property bool   same: source.player === BarActivity.player
    readonly property string title: root.has ? source.title : "Nothing playing"
    readonly property string art: source.artUrl

    implicitHeight: 2 * root.pad + coverSlot.height + root.theme.px(14) + seek.height + root.theme.px(10) + keys.height

    PlayerSource {
        id: source
        live: root.live
        visible: false
        // The one the bar shows, until another is chosen here.
        property bool picked: false
        function follow() {
            const i = filteredPlayers.indexOf(BarActivity.player)
            if (!picked && i >= 0) selectedPlayerIndex = i
        }
        function other() { picked = true; selectedPlayerIndex = (selectedPlayerIndex + 1) % filteredPlayers.length }
        onFilteredPlayersChanged: Qt.callLater(source.follow)
        Component.onCompleted: source.follow()
    }
    Connections { target: BarActivity; function onPlayerChanged() { source.follow() } }
    onLiveChanged: if (!root.live) { source.picked = false; source.follow() }

    Item {
        width: parent.width; height: root.height - 2 * root.pad

        Item { id: coverSlot; width: root.theme.px(76); height: width }
        Item {
            id: titleSlot
            x: coverSlot.width + root.theme.px(14)
            y: coverSlot.height / 2 - height + (who.visible || which.visible ? 0 : height / 2)
            width: parent.width - x; height: root.theme.px(22)
        }
        BarText {
            id: who
            x: titleSlot.x; y: titleSlot.y + titleSlot.height
            width: titleSlot.width; height: root.theme.px(20)
            visible: text !== ""
            k: root.k; text: source.artist; textFormat: Text.PlainText
            color: Theme.textSecondary; elide: Text.ElideRight
        }
        // More than one plays: which one this is, and on to the next.
        PanelButton {
            id: which
            objectName: "otherPlayer"
            visible: source.filteredPlayers.length > 1
            anchors { right: parent.right; bottom: parent.bottom }
            text: source._playerLabel(source.player)
            label: "Player: " + text + ". Show the next one"
            width: Math.min(implicitWidth, (parent.width - keys.width) / 2 - root.theme.px(4))
            clip: true
            onActivated: source.other()
        }

        Item {
            id: seek
            objectName: "seek"
            readonly property bool seekable: root.has && source.player.canControl && source.player.canSeek && source.length > 0
            readonly property real share: hand.pressed ? hand.at : Math.max(0, Math.min(1, source._progress))
            function to(s) {
                const t = Math.max(0, Math.min(source.length, s))
                source.player.position = t
                source._pos = t
            }
            anchors { left: parent.left; right: parent.right; bottom: keys.top; bottomMargin: root.theme.px(10) }
            height: root.theme.px(24) + times.height
            enabled: seek.seekable
            activeFocusOnTab: seek.seekable
            Accessible.role: Accessible.Slider
            Accessible.name: "Position"
            Accessible.description: source._fmt(source._pos) + " of " + source._fmt(source.length)
            // Left and Right 5 s, Page Up and Down 30 s, Home the start.
            Keys.onPressed: function (event) {
                const by = { [Qt.Key_Right]: 5, [Qt.Key_Left]: -5, [Qt.Key_PageUp]: 30, [Qt.Key_PageDown]: -30 }[event.key]
                if (by !== undefined) seek.to(source._pos + by)
                else if (event.key === Qt.Key_Home) seek.to(0)
                else return
                InputModality.key(event)
                event.accepted = true
            }
            Rectangle {
                id: track
                y: root.theme.px(10)
                width: parent.width; height: root.theme.px(4); radius: height / 2
                color: Theme.surfaceSelected
                Rectangle { width: knob.x + knob.width / 2; height: parent.height; radius: height / 2; color: Theme.textPrimary; visible: seek.share > 0 || seek.seekable }
            }
            Rectangle {
                id: knob
                visible: seek.seekable
                width: root.theme.px(14); height: width; radius: width / 2
                x: seek.share * (seek.width - width)
                anchors.verticalCenter: track.verticalCenter
                color: Theme.textPrimary
                scale: Motion.reduced ? 1 : hand.pressed || over.hovered ? 1.2 : 1
                Behavior on scale { NumberAnimation { duration: Motion.hover } }
            }
            Rectangle {
                anchors.fill: track; anchors.margins: -root.theme.px(7)
                radius: height / 2; color: "transparent"; border.width: 2; border.color: Theme.accentText
                visible: seek.activeFocus && InputModality.keyboard
            }
            HoverHandler { id: over; enabled: seek.seekable; cursorShape: Qt.PointingHandCursor }
            MouseArea {
                id: hand
                property real at: 0
                width: parent.width; height: root.theme.px(24)
                enabled: seek.seekable; preventStealing: true
                function where(x) { hand.at = Math.max(0, Math.min(1, (x - knob.width / 2) / (width - knob.width))) }
                onPressed: e => hand.where(e.x)
                onPositionChanged: e => { if (pressed) hand.where(e.x) }
                onReleased: seek.to(hand.at * source.length)
            }
            Item {
                id: times
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: root.theme.px(16)
                visible: root.has && source.length > 0
                BarText { k: root.k; text: source._fmt(hand.pressed ? hand.at * source.length : source._pos); font.pixelSize: root.theme.fs(11); font.weight: Font.Normal; color: Theme.textSecondary }
                BarText { anchors.right: parent.right; k: root.k; text: source._fmt(source.length); font.pixelSize: root.theme.fs(11); font.weight: Font.Normal; color: Theme.textSecondary }
            }
        }
        Row {
            id: keys
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            height: root.theme.px(40)
            spacing: root.theme.px(14)
            readonly property bool can: root.has && source.player.canControl
            BarGlyphButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: "prev"; label: "Previous track"
                interactive: keys.can && source.player.canGoPrevious
                onActivated: source.player.previous()
            }
            BarGlyphButton {
                id: play
                objectName: "playPause"
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: root.theme.px(40)
                art: ({})
                label: root.playing ? "Pause" : "Play"
                interactive: keys.can && source.player.canTogglePlaying
                onActivated: source.player.isPlaying = !source.player.isPlaying
                // One turns into the other.
                component Face: BarIcon {
                    property bool on: false
                    anchors.centerIn: parent
                    size: root.theme.px(26); color: Theme.textPrimary
                    opacity: on ? 1 : 0
                    scale: on || Motion.reduced ? 1 : 0.4
                    Behavior on opacity { MotionFade {} }
                    Behavior on scale { MotionMove { role: "state"; curve: Motion.defaultSpatial } }
                }
                Face { name: "pause"; on: root.playing }
                Face { name: "play";  on: !root.playing }
            }
            BarGlyphButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: "next"; label: "Next track"
                interactive: keys.can && source.player.canGoNext
                onActivated: source.player.next()
            }
        }
    }
}
