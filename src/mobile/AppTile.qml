import QtQuick
import "../"
import "../services"

// An app's icon and name: tap to open, hold for what else it can do.
Item {
    id: root

    required property var entry
    readonly property ThemeSet theme: Phone.theme
    readonly property bool running: MobileState.runningFor(root.entry) !== null
    height: root.theme.px(92)

    Accessible.role: Accessible.Button
    Accessible.name: root.entry ? root.entry.name : ""
    Accessible.onPressAction: root.open()

    function open() {
        const at = icon.mapToItem(null, 0, 0)
        MobileState.launch(root.entry, Qt.rect(at.x, at.y, icon.width, icon.height))
    }

    scale: area.pressed ? 0.94 : 1
    Behavior on scale { NumberAnimation { duration: area.pressed ? Motion.pressIn : Motion.pressOut } }

    Item {
        id: icon
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: root.theme.px(6) }
        width: root.theme.px(56); height: width
        AppIcon { anchors.fill: parent; entry: root.entry }
    }
    Text {
        anchors { top: icon.bottom; topMargin: root.theme.px(6); left: parent.left; right: parent.right
                  leftMargin: root.theme.px(2); rightMargin: root.theme.px(2) }
        horizontalAlignment: Text.AlignHCenter
        text: root.entry ? root.entry.name : ""
        elide: Text.ElideRight; color: Theme.textPrimary
        font.family: Theme.fontUi; font.pixelSize: root.theme.fs(13)
    }
    Rectangle {
        visible: root.running
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        width: root.theme.px(12); height: root.theme.px(3); radius: height / 2
        color: Theme.active
    }
    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: root.open()
        pressAndHoldInterval: 450
        onPressAndHold: MobileState.openSheet("app", root.entry)
    }
}
