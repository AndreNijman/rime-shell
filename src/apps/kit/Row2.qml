import QtQuick
import "../../"
import "../../mobile"

// One row of a Group: its name, what is true of it if that says something the
// name does not, and at the end a word, a count that waits for the person, and
// an arrow where a page opens. `glyph` is for a page that is found by its
// symbols; most have none.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string glyph: ""
    property string label: ""
    property string detail: ""
    property string end: ""
    property color ink: PhoneLook.pageInk               // of the symbol
    property color labelInk: PhoneLook.pageInk
    property color detailInk: PhoneLook.pageSecond
    property int badge: 0
    property bool dim: false
    property bool leads: true           // false: nothing happens on a tap
    property bool opens: root.leads     // a page; false for what is done on the spot
    property string mark: ""            // a symbol at the end: the one chosen
    property color endInk: PhoneLook.pageSecond
    property alias ending: tail.data        // more for the end of the row, such as a switch
    signal tapped()

    readonly property real _side: ground.end
    readonly property real _start: root._side + (root.glyph !== "" ? circle.width + root.theme.px(PhoneLook.edge) : 0)
    height: Math.max(root.theme.px(64), words.implicitHeight + 2 * root.theme.px(PhoneLook.edge))
    Accessible.role: root.leads ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.label + (root.detail !== "" ? ", " + root.detail : "") + (root.badge > 0 ? ", " + root.badge + " waiting for you" : "")
    Accessible.onPressAction: if (root.leads) root.tapped()

    RowGround { id: ground; pressed: area.pressed && area.containsMouse; inset: root._start }
    Rectangle {
        id: circle
        visible: root.glyph !== ""
        x: root._side - root.theme.px(PhoneLook.tight); anchors.verticalCenter: parent.verticalCenter
        width: root.theme.px(42); height: width; radius: width / 2; color: PhoneLook.pageHigh; opacity: root.dim ? 0.6 : 1
        Symbol { anchors.centerIn: parent; glyph: root.glyph; size: 20; color: root.ink }
    }
    Column {
        id: words
        anchors { left: parent.left; leftMargin: root._start; right: tail.left; rightMargin: root.theme.px(PhoneLook.gap); verticalCenter: parent.verticalCenter }
        Line { width: parent.width; text: root.label; color: root.labelInk; elide: Text.ElideRight; maximumLineCount: root.leads ? 2 : 6; opacity: root.dim ? 0.6 : 1 }
        Line { width: parent.width; visible: text !== ""; text: root.detail; size: PhoneLook.text.small; quiet: true; color: root.detailInk; elide: Text.ElideRight; maximumLineCount: root.leads ? 2 : 6 }
    }
    MouseArea { id: area; x: -ground.reach; width: parent.width - 2 * x; height: parent.height; enabled: root.leads; onClicked: root.tapped() }
    Row {
        id: tail
        anchors { right: parent.right; rightMargin: root._side; verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(PhoneLook.gap)
        Line { visible: root.end !== ""; text: root.end; size: PhoneLook.text.small; quiet: true; color: root.endInk; anchors.verticalCenter: parent.verticalCenter }
        Line { visible: root.badge > 0; text: root.badge; strong: true; anchors.verticalCenter: parent.verticalCenter }
        Symbol { visible: root.mark !== ""; glyph: root.mark; color: PhoneLook.pageInk; anchors.verticalCenter: parent.verticalCenter }
        Chevron { visible: root.opens; anchors.verticalCenter: parent.verticalCenter }
    }
}
