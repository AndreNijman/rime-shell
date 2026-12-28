import QtQuick
import QtQuick.Effects
import "../"
import "../services"
import "../theme/appicons.js" as Icons

// An app's icon: one shape in one colour on a ground they all share. The apps a
// phone starts with have Rime's own shapes (appicons.js); another keeps the icon
// its maker drew, set into the same ground, and one nothing is known of is its
// first letter. In the dock there is no ground (`bare`).
Item {
    id: root
    property var entry: null
    property string fallback: ""
    property string given: ""           // a picture that came with it, where there is no app
    property bool bare: false
    property color ground: PhoneLook.iconGround
    readonly property color ink: root.bare || root.ground.hslLightness < 0.5 ? PhoneLook.navInk : PhoneLook.pageInk
    readonly property bool white: root.ink.hslLightness > 0.5
    readonly property string sign: root.entry ? Icons.signOf(root.entry.id) : ""
    readonly property string source: {
        if (root.sign !== "") return root.sign === "cal" ? "" : Qt.resolvedUrl("icons/" + root.sign + (root.white ? "" : "-day") + ".png")
        IconService.revision
        return root.entry || root.given === "" ? IconService.forEntry(root.entry) : root.given
    }
    readonly property string title: (root.entry ? root.entry.name : root.fallback) || "?"

    readonly property string under: Icons.GROUNDS.indexOf(String(root.ground)) < 0 ? "" : Qt.resolvedUrl("icons/on-" + String(root.ground).slice(1) + ".png")
    Image { anchors.fill: parent; visible: !root.bare; source: root.under; sourceSize: Qt.size(Math.max(1, width), Math.max(1, height)) }
    Rectangle { anchors.fill: parent; visible: !root.bare && root.under === ""; radius: width * 0.3; color: root.ground }

    component Letters: Text {
        readonly property real unit: root.width / 64
        anchors.horizontalCenter: parent.horizontalCenter
        color: root.ink; font.family: PhoneLook.font; font.weight: Font.DemiBold
    }
    Item {
        id: art
        anchors.fill: parent
        // Grey as the others, where Settings says so. That is a shader: without one the
        // icon keeps its colours. It hangs on the source and not on the picture's status:
        // a window that changes scale loads its pictures again while Qt goes through its
        // items, and a layer that comes off there takes the shell with it.
        layer.enabled: SettingsService.iconStyle === "tinted" && root.sign === "" && root.source !== "" && !Phone.painted
        layer.effect: MultiEffect { saturation: -1 }
        Image {
            id: image
            anchors.centerIn: parent
            width: root.sign !== "" ? root.width : Math.round(root.width * 0.68); height: width
            source: root.source
            sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
            asynchronous: true
            fillMode: Image.PreserveAspectFit
        }
    }
    Letters {
        visible: root.sign === "" && image.status !== Image.Ready
        anchors.verticalCenter: parent.verticalCenter
        text: root.title.charAt(0).toUpperCase()
        font.pixelSize: Math.max(7, Math.round(root.height * 0.46))
    }
    Loader {
        anchors.fill: parent
        active: root.sign === "cal"
        sourceComponent: Item {
            Letters { y: 19 * unit - baselineOffset; text: Qt.formatDate(Time.date, "ddd").toUpperCase(); opacity: 0.65; font.pixelSize: Math.max(4, 9.5 * unit) }
            Letters { y: 48 * unit - baselineOffset; text: Time.date.getDate(); font.pixelSize: Math.max(8, 29 * unit); font.letterSpacing: -1.5 * unit }
        }
    }
}
