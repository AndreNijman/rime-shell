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
    property string mark: ""            // a symbol at the end, in the accent: the one chosen
    property color endInk: PhoneLook.pageSecond
    signal tapped()

    readonly property real _start: root.glyph !== "" ? root.theme.px(40) : 0
    height: Math.max(root.theme.px(58), words.implicitHeight + root.theme.px(20))
    Accessible.role: root.leads ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.label + (root.detail !== "" ? ", " + root.detail : "") + (root.badge > 0 ? ", " + root.badge + " waiting for you" : "")
    Accessible.onPressAction: if (root.leads) root.tapped()

    RowGround { pressed: area.pressed && area.containsMouse }
    Symbol { visible: root.glyph !== ""; anchors.verticalCenter: parent.verticalCenter; glyph: root.glyph; color: root.ink; opacity: root.dim ? 0.6 : 1 }
    Column {
        id: words
        anchors { left: parent.left; leftMargin: root._start; right: tail.left; rightMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
        Line { width: parent.width; text: root.label; color: root.labelInk; elide: Text.ElideRight; maximumLineCount: root.leads ? 2 : 6; opacity: root.dim ? 0.7 : 1 }
        Line { width: parent.width; visible: text !== ""; text: root.detail; size: PhoneLook.text.detail; quiet: true; color: root.detailInk; elide: Text.ElideRight; maximumLineCount: 2 }
    }
    Row {
        id: tail
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(8)
        Line { visible: root.end !== ""; text: root.end; size: PhoneLook.text.plain; quiet: true; color: root.endInk; anchors.verticalCenter: parent.verticalCenter }
        Line { visible: root.badge > 0; text: root.badge; weight: 700; color: PhoneLook.appAccent; anchors.verticalCenter: parent.verticalCenter }
        Symbol { visible: root.mark !== ""; glyph: root.mark; color: PhoneLook.appAccent; anchors.verticalCenter: parent.verticalCenter }
        Chevron { visible: root.opens; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: area; x: -root.theme.px(PhoneLook.margin); width: parent.width - 2 * x; height: parent.height; enabled: root.leads; onClicked: root.tapped() }
}
