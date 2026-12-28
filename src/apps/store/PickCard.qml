import QtQuick
import Quickshell
import "../kit"
import "../../"
import "../../mobile"
import "words.js" as Words

// One app worth having, in the colour of its own icon: another each week.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var app: null
    readonly property color hue: {
        let best = null
        for (const c of drawn.colors) if (c.hslLightness > 0.12 && c.hslLightness < 0.9 && (best === null || c.hslSaturation > best.hslSaturation)) best = c
        return best && best.hslSaturation > 0.15 ? Qt.hsla(best.hslHue, Math.min(0.5, best.hslSaturation), 0.3, 1) : Qt.hsla(Words.hue(root.app ? root.app.id : ""), 0.36, 0.3, 1)
    }
    signal tapped()

    height: root.theme.px(188); radius: root.theme.px(30)
    color: root.hue
    ColorQuantizer { id: drawn; depth: 3; rescaleSize: 32; source: root.app && root.app.icon.startsWith("/") ? "file://" + root.app.icon : "" }
    Accessible.role: Accessible.Button
    Accessible.name: "Pick of the week: " + (root.app ? root.app.name : "")
    Accessible.description: root.app ? root.app.summary : ""
    Accessible.onPressAction: root.tapped()
    scale: area.pressed && area.containsMouse && !Motion.reduced ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: area.pressed ? Motion.pressIn : Motion.pressOut } }

    AppPicture { app: root.app; width: root.theme.px(104); height: width; anchors { right: parent.right; rightMargin: root.theme.px(20); top: parent.top; topMargin: root.theme.px(18) } }
    Line { x: root.theme.px(20); y: root.theme.px(18); text: "Pick of the week"; size: 14; strong: true; color: Theme.fixedLight }
    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.theme.px(20) }
        Line { width: parent.width - (root.app && root.app.icon !== "" ? root.theme.px(110) : 0); text: root.app ? root.app.name : ""; title: true; size: 27; color: Theme.fixedLight; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        Line { width: parent.width; text: root.app ? root.app.summary : ""; size: 15.5; color: Theme.fixedLight; maximumLineCount: 2; elide: Text.ElideRight }
    }
    MouseArea { id: area; anchors.fill: parent; onClicked: root.tapped() }
}
