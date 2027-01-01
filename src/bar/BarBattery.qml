import QtQuick
import "../"
import "../services"

// The battery: a cell that fills with the charge, a bolt while it charges.
Item {
    id: root
    required property real  k
    required property color ink
    required property color fill
    required property real  level       // 0..1
    required property bool  charging
    implicitWidth: Math.round(27 * k); implicitHeight: Math.round(14 * k)

    Rectangle {
        width: Math.round(23 * root.k); height: parent.height
        radius: 4 * root.k
        color: "transparent"
        border.width: Math.max(1, 1.5 * root.k)
        border.color: Qt.alpha(root.ink, 0.6)
        Rectangle {
            readonly property real inset: Math.round(3 * root.k)
            x: inset; y: inset
            width: Math.max(Math.round(2 * root.k), (parent.width - 2 * inset) * Math.max(0, Math.min(1, root.level)))
            height: parent.height - 2 * inset
            radius: 1.8 * root.k
            color: root.fill
        }
    }
    Rectangle {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(1, Math.round(2 * root.k)); height: Math.round(5 * root.k); radius: width / 2
        color: Qt.alpha(root.ink, 0.6)
    }
    BarIcon {
        visible: root.charging
        name: "bolt"
        x: Math.round(11.5 * root.k) - width / 2
        anchors.verticalCenter: parent.verticalCenter
        size: Math.round(13 * root.k)
        color: root.ink
    }
}
