import QtQuick
import "../../"
import "../../mobile"
import "../kit"
import "camera.js" as Cam

// Everything by hand: five settings with what each is now, and the scale of the
// one that is open. What nobody has set follows the camera, in grey.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var camera: null
    property int open: 0
    readonly property var now: root.camera ? root.camera.now : ({})
    readonly property bool focuses: { const l = root.camera ? root.camera.lenses.find(l => l.role === (root.camera.front ? "front" : root.camera.zoom < 0.999 ? "wide" : "main")) : null; return l ? l.focuses : false }
    readonly property var all: [
        { name: "Shutter", key: "shutter", auto: 0, steps: Cam.SHUTTERS, say: v => Cam.shutter(v) },
        { name: "ISO", key: "iso", auto: 0, steps: Cam.ISOS, say: v => String(Math.round(v)) },
        { name: "Light", key: "ev", auto: 0, steps: Cam.EVS, say: v => Cam.ev(v) },
        { name: "Colour", key: "kelvin", auto: 0, steps: Cam.KELVINS, say: v => Cam.kelvin(v) },
        { name: "Focus", key: "distance", auto: -1, steps: Cam.DISTANCES, say: v => Cam.nearest(Cam.DISTANCES, v).name }
    ]
    readonly property var one: root.all[root.open]
    function mine(i) { const o = root.all[i]; return root.camera !== null && Math.abs(root.camera[o.key] - o.auto) > 0.001 }
    function value(i) { const o = root.all[i]; return !root.camera ? 0 : root.mine(i) || o.key === "ev" ? root.camera[o.key] : root.now[o.key] || 0 }
    height: cells.height + root.theme.px(PhoneLook.tight) + ruler.height

    Item {
        id: cells
        x: root.theme.px(PhoneLook.edge); width: parent.width - 2 * x; height: root.theme.px(56)
        readonly property real cell: width / root.all.length
        Rectangle {
            x: root.open * cells.cell; width: cells.cell; height: parent.height; radius: root.theme.px(PhoneLook.corner.inner); color: PhoneLook.pageButton
            Behavior on x { enabled: !Motion.reduced; Soft { duration: Motion.softTab } }
        }
        Repeater {
            model: root.all
            Item {
                id: cell
                required property int index
                required property var modelData
                readonly property bool on: root.open === cell.index
                readonly property bool able: cell.modelData.key !== "distance" || root.focuses
                x: index * cells.cell; width: cells.cell; height: cells.height; opacity: able ? 1 : 0.4
                Accessible.role: Accessible.RadioButton; Accessible.name: cell.modelData.name; Accessible.checked: cell.on
                Accessible.onPressAction: root.open = cell.index
                Column {
                    anchors.centerIn: parent; spacing: root.theme.px(1)
                    Line { anchors.horizontalCenter: parent.horizontalCenter; text: cell.modelData.name; size: PhoneLook.text.caption; weight: 600; color: cell.on ? PhoneLook.pageButtonInk : PhoneLook.pageSecond; wrapMode: Text.NoWrap }
                    Line { anchors.horizontalCenter: parent.horizontalCenter; text: cell.able ? cell.modelData.say(root.value(cell.index)) || "…" : "Fixed"; size: PhoneLook.text.small; weight: 600; wrapMode: Text.NoWrap
                           color: cell.on ? PhoneLook.pageButtonInk : root.mine(cell.index) ? PhoneLook.pageInk : PhoneLook.pageSecond }
                }
                MouseArea { anchors.fill: parent; enabled: cell.able; onClicked: { Haptics.play("tick"); root.open = cell.index } }
            }
        }
    }
    Ruler {
        id: ruler
        anchors { top: cells.bottom; topMargin: root.theme.px(PhoneLook.tight); left: parent.left; right: auto.left }
        name: root.one.name; steps: root.one.steps; lit: root.mine(root.open)
        value: Cam.nearest(root.one.steps, root.value(root.open)).value
        onMoved: v => { root.camera[root.one.key] = v }
    }
    PillButton {
        id: auto
        anchors { right: parent.right; rightMargin: root.theme.px(PhoneLook.edge); verticalCenter: ruler.verticalCenter }
        small: true; enabled: root.mine(root.open); label: root.one.key === "ev" ? "Zero" : "Auto"; name: root.one.name + " by itself"
        onTapped: root.camera[root.one.key] = root.one.auto
    }
}
