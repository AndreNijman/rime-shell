import QtQuick
import Rime.Camera
import "../../"
import "../../mobile"
import "../kit"
import "camera.js" as Cam

// Every look on what the camera sees now. A tap on the one that is on opens how
// strong it is. Those of a pack have a row of their own.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var camera: null
    property var liked: []
    property string pack: ""
    readonly property var packs: Cam.packs(root.camera ? root.camera.looks : [], root.liked)
    // The row the look that is on stands in.
    function find() { const l = root.camera.looks.find(l => l.id === root.camera.look); root.pack = l ? l.pack : "" }
    onPacksChanged: if (!root.packs.includes(root.pack)) root.find()
    onVisibleChanged: if (root.visible && !Cam.row(root.camera.looks, root.liked, root.pack).some(l => l.id === root.camera.look)) root.find()
    signal more()           // looks of one's own
    signal strength()
    height: root.theme.px(92) + (names.visible ? names.height : 0)
    Flickable {
        id: names
        visible: root.packs.length > 1
        width: parent.width; height: Phone.touch; boundsBehavior: Flickable.StopAtBounds
        contentWidth: words.width + 2 * words.x; flickableDirection: Flickable.HorizontalFlick; clip: true
        Choice {
            id: words
            x: root.theme.px(PhoneLook.edge); size: PhoneLook.text.small
            options: root.packs.map(p => ({ value: p, name: Cam.packName(p) })); value: root.pack
            onChosen: v => { Haptics.play("tick"); root.pack = v; list.contentX = -list.leftMargin }
        }
    }
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: root.theme.px(92)
        orientation: ListView.Horizontal; spacing: root.theme.px(PhoneLook.gap); boundsBehavior: Flickable.StopAtBounds
        leftMargin: root.theme.px(PhoneLook.edge); rightMargin: leftMargin
        model: root.camera ? Cam.row(root.camera.looks, root.liked, root.pack) : []
        reuseItems: true; cacheBuffer: 3 * root.theme.px(66 + PhoneLook.gap)
        delegate: Item {
            id: one
            required property var modelData
            readonly property bool on: root.camera.look === one.modelData.id
            width: root.theme.px(66); height: list.height
            Accessible.role: Accessible.RadioButton; Accessible.name: "Look " + one.modelData.name; Accessible.checked: one.on
            Accessible.onPressAction: area.act()
            Item {
                id: tile
                width: parent.width; height: width
                scale: area.pressed && !Motion.reduced ? 0.96 : 1
                Behavior on scale { Soft { duration: area.pressed ? Motion.softPress : Motion.softLift } }
                Rectangle { anchors.fill: parent; color: PhoneLook.pageRaised }
                LookTile { anchors.fill: parent; camera: root.camera; look: one.modelData.id }
                Mask { corner: root.theme.px(PhoneLook.corner.inner) }
                Rectangle { anchors.fill: parent; visible: one.on; radius: root.theme.px(PhoneLook.corner.inner); color: "transparent"; border { width: root.theme.px(2.5); color: PhoneLook.pageInk } }
                Rectangle {
                    visible: one.on && one.modelData.id !== ""
                    anchors.centerIn: parent; width: root.theme.px(32); height: width; radius: width / 2; color: PhoneLook.page
                    Symbol { anchors.centerIn: parent; glyph: "sliders"; size: 18 }
                }
            }
            Line {
                anchors { top: tile.bottom; topMargin: root.theme.px(PhoneLook.tight); horizontalCenter: parent.horizontalCenter }
                width: parent.width + root.theme.px(PhoneLook.gap) - root.theme.px(6); horizontalAlignment: Text.AlignHCenter
                text: one.modelData.name + (one.on && root.camera.strength < 0.995 && one.modelData.id !== "" ? " " + Math.round(root.camera.strength * 100) : "")
                size: PhoneLook.text.caption; weight: 600; quiet: !one.on; elide: Text.ElideMiddle; wrapMode: Text.NoWrap
            }
            MouseArea { id: area; anchors.fill: parent; onClicked: act(); function act() { if (one.on && one.modelData.id !== "") root.strength(); else { Haptics.play("tick"); root.camera.strength = 1; root.camera.look = one.modelData.id } } }
        }
        footer: Item {
            width: root.theme.px(66 + PhoneLook.gap); height: list.height
            PillButton { x: root.theme.px(PhoneLook.gap); width: root.theme.px(66); height: width; outlined: true; glyph: "plus"; name: "Add a look"; onTapped: root.more() }
            Line { x: root.theme.px(PhoneLook.gap); y: root.theme.px(66 + PhoneLook.tight); width: root.theme.px(66); horizontalAlignment: Text.AlignHCenter; text: "Add"; size: PhoneLook.text.caption; weight: 600; quiet: true }
        }
    }
}
