import QtQuick
import "../"
import "../services"

// An app's icon and name, or a folder's: tap to open, hold for what else it can
// do. Where it can be moved (`movable`), a hold lifts it, and it is only the menu
// if the finger then lets go without going anywhere.
Item {
    id: root

    property var entry: null
    property var apps: []               // a folder's, instead of an entry
    property string folderName: ""
    property color ink: root.onPicture ? PhoneLook.overPicture : PhoneLook.ink
    property bool named: true
    property bool onPicture: false      // its name is over the wallpaper
    property bool docked: false         // in the dock: no ground under it
    property bool movable: false
    // It is drawn this much lower while home comes up. What takes the finger is
    // at its place already: a quick thumb aims at that.
    property real low: 0
    readonly property ThemeSet theme: Phone.theme
    readonly property bool folder: root.apps.length > 0
    readonly property bool waiting: root.folder ? root.apps.some(e => MobileNotes.waitingFor(e)) : MobileNotes.waitingFor(root.entry)
    readonly property string title: root.folder ? root.folderName || "Folder" : root.entry ? root.entry.name : ""
    height: root.theme.px(root.named ? 96 : 70)

    signal opened()
    signal lifted(real x, real y)       // held; from here on it is carried
    signal carried(real x, real y)
    signal dropped()
    property bool held: false

    Accessible.role: Accessible.Button
    Accessible.name: root.title + (root.folder ? ", folder of " + root.apps.length + " apps" : "") + (root.waiting ? ", has notifications" : "")
    Accessible.onPressAction: root.open()

    function open() {
        root.opened()
        if (root.folder) return
        const at = icon.mapToItem(null, 0, 0)
        MobileState.launch(root.entry, Qt.rect(at.x, at.y, icon.width, icon.height))
    }
    function menu() { if (!root.folder) MobileState.openSheet("app", root.entry); else root.opened() }

    scale: root.held ? 1.1 : area.pressed && Motion.pressScale < 1 ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: area.pressed ? Motion.softPress : Motion.softLift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.soft } }

    Item {
        id: icon
        transform: Translate { y: root.low }
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: root.theme.px(4) }
        width: root.theme.px(62); height: width
        // Its app is on the way here, as this icon.
        AppIcon { anchors.fill: parent; entry: root.entry; bare: root.docked
                  visible: !root.folder && !(root.movable ? MobileState.flying !== null && MobileState.flying === root.entry
                                                         : MobileState.launching !== null && MobileState.launching.listed && MobileState.launching.entry === root.entry) }
        Rectangle {
            anchors.fill: parent; radius: width * 0.3
            visible: root.folder; color: root.docked ? PhoneLook.dusk.off : PhoneLook.iconGround
            Grid {
                anchors.centerIn: parent
                columns: 2; spacing: root.theme.px(4)
                Repeater { model: root.apps.slice(0, 4); AppIcon { required property var modelData; entry: modelData; width: root.theme.px(22); height: width; ground: PhoneLook.raised } }
            }
        }
        // Something in there is waiting to be read.
        Rectangle {
            visible: root.waiting
            anchors { right: parent.right; top: parent.top; margins: root.theme.px(root.docked ? 4 : -5) }
            width: root.theme.px(19); height: width; radius: width / 2
            color: PhoneLook.block; border.width: root.theme.px(3); border.color: root.docked ? PhoneLook.nav : root.onPicture ? PhoneLook.lockNote : PhoneLook.page
        }
    }
    Text {
        visible: root.named
        transform: Translate { y: root.low }
        anchors { top: icon.bottom; topMargin: root.theme.px(6); left: parent.left; right: parent.right
                  leftMargin: root.theme.px(2); rightMargin: root.theme.px(2) }
        horizontalAlignment: Text.AlignHCenter
        // "Settings" is enough here: it is all Rime. A long name is set smaller before it is cut.
        text: root.title.replace(/^Rime (?=\S)/, ""); textFormat: Text.PlainText
        fontSizeMode: Text.HorizontalFit; minimumPixelSize: root.theme.fs(11)
        elide: Text.ElideRight; color: root.ink
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.label); font.weight: Font.Medium
        style: root.onPicture ? Text.Outline : Text.Normal; styleColor: PhoneLook.wordEdge
    }
    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: root.held
        onClicked: root.open()
        pressAndHoldInterval: 450
        property point from
        property bool gone: false
        onPressAndHold: m => {
            Haptics.play("click")
            if (!root.movable) { root.menu(); return }
            from = Qt.point(m.x, m.y); gone = false
            root.held = true
        }
        onPositionChanged: m => {
            if (!root.held) return
            const p = mapToItem(null, m.x, m.y)
            if (!gone && Math.hypot(m.x - from.x, m.y - from.y) < root.theme.px(8)) return
            if (!gone) { gone = true; root.lifted(p.x, p.y) }
            root.carried(p.x, p.y)
        }
        onReleased: { if (!root.held) return; root.held = false; if (gone) { Haptics.play("tick"); root.dropped() } else root.menu() }
        onCanceled: { if (!root.held) return; root.held = false; if (gone) root.dropped() }
    }
}
