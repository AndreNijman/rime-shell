import QtQuick
import "../"
import "../services"

// An app's icon, or its first letter where the theme has none.
Item {
    id: root
    property var entry: null
    property string fallback: ""
    readonly property string source: { IconService.revision; return IconService.forEntry(root.entry) }

    Rectangle {
        anchors.fill: parent
        visible: image.status !== Image.Ready
        radius: width * 0.28
        color: Theme.accentContainer
        Text {
            anchors.centerIn: parent
            text: ((root.entry ? root.entry.name : root.fallback) || "?").charAt(0).toUpperCase()
            color: Theme.textOnAccentContainer
            font.family: Theme.fontUi; font.pixelSize: Math.max(7, Math.round(root.height * 0.46)); font.weight: Font.DemiBold
        }
    }
    Image {
        id: image
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(Math.max(1, root.width), Math.max(1, root.height))
        asynchronous: true
        fillMode: Image.PreserveAspectFit
    }
}
