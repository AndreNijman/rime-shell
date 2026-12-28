import QtQuick
import "../../"
import "../../mobile"
import "../kit"

// A scale that is drawn past its mark by a finger and comes to rest on a step.
// `steps` is [{ value, name, whole }]; `moved` is said only for a finger.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var steps: []
    property real value: 0
    property string name: ""
    property bool lit: true             // false: it follows, and nobody has set it
    readonly property bool held: list.dragging || list.flicking || list.moving
    signal moved(real value)
    function index() { let best = 0; for (let i = 1; i < root.steps.length; i++) if (Math.abs(root.steps[i].value - root.value) < Math.abs(root.steps[best].value - root.value)) best = i; return best }
    function follow() { if (!root.held && root.steps.length > 0) { list._mine = true; list.currentIndex = root.index(); list.positionViewAtIndex(list.currentIndex, ListView.SnapPosition); list._mine = false } }
    onValueChanged: root.follow()
    onStepsChanged: Qt.callLater(root.follow)
    Component.onCompleted: root.follow()

    height: root.theme.px(52); clip: true
    Accessible.role: Accessible.Slider; Accessible.name: root.name
    ListView {
        id: list
        property bool _mine: false
        readonly property real one: root.theme.px(11)
        anchors.fill: parent
        orientation: ListView.Horizontal; boundsBehavior: Flickable.StopAtBounds
        model: root.steps; interactive: root.enabled
        snapMode: ListView.SnapToItem; highlightRangeMode: ListView.StrictlyEnforceRange; highlightMoveDuration: 0
        preferredHighlightBegin: (width - one) / 2; preferredHighlightEnd: (width + one) / 2
        flickDeceleration: 2600; maximumFlickVelocity: 2400
        onWidthChanged: Qt.callLater(root.follow)
        onCurrentIndexChanged: if (!_mine && root.held && root.steps[currentIndex]) { Haptics.play("tick"); root.moved(root.steps[currentIndex].value) }
        onMovementEnded: root.follow()
        delegate: Item {
            required property var modelData
            width: list.one; height: list.height
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                width: root.theme.px(1.5); height: root.theme.px(modelData.whole ? 20 : 10); radius: width / 2
                color: modelData.whole ? PhoneLook.pageSecond : PhoneLook.outline
            }
        }
    }
    Rectangle { anchors.centerIn: parent; width: root.theme.px(3); height: root.theme.px(34); radius: width / 2; color: root.lit ? PhoneLook.pageInk : PhoneLook.pageSecond }
}
