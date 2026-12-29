import QtQuick
import "../../"
import "../../mobile"

// A row of a page where something is set up: thin lines, no card. It holds its
// words as they are, or whatever is put in it instead, such as a WordChoice.
Item {
    id: root
    property string text: ""
    property string detail: ""          // a second line
    property string end: ""             // what stands at the right
    property string hint: ""            // shown quietly while there is no text
    property bool leads: false          // a tap does something
    property bool opens: root.leads     // a page; false for what is done on the spot
    property bool under: false          // the last one closes with a line of its own
    property int size: 19
    property real tall: 76
    default property alias content: holder.data
    signal tapped()

    readonly property real side: Phone.theme.px(PhoneLook.inset)
    implicitHeight: Math.max(Phone.theme.px(root.tall), words.implicitHeight + Phone.theme.px(28))
    height: implicitHeight
    Accessible.role: root.text === "" && root.hint === "" ? Accessible.Grouping : root.leads ? Accessible.Button : Accessible.StaticText
    Accessible.name: (root.text || root.hint) + (root.detail !== "" ? ", " + root.detail : "") + (root.end !== "" ? ", " + root.end : "")
    Accessible.onPressAction: if (root.leads) root.tapped()

    Rectangle { visible: area.pressed && area.containsMouse; x: -root.side; width: parent.width + 2 * root.side; height: parent.height; color: PhoneLook.pageRaised }
    Rectangle { width: parent.width; height: 1; color: PhoneLook.outline }
    Rectangle { visible: root.under; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: PhoneLook.outline }
    Column {
        id: words
        anchors { left: parent.left; right: tail.left; rightMargin: tail.width > 0 ? Phone.theme.px(12) : 0; verticalCenter: parent.verticalCenter }
        spacing: Phone.theme.px(3)
        Line { width: parent.width; visible: text !== ""; text: root.text || root.hint; size: root.size; weight: 500; color: root.text === "" ? PhoneLook.pageSecond : PhoneLook.pageInk; maximumLineCount: 6; elide: Text.ElideRight }
        Line { width: parent.width; visible: text !== ""; text: root.detail; size: PhoneLook.text.small; quiet: true; maximumLineCount: 4; elide: Text.ElideRight }
    }
    Row {
        id: tail
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: Phone.theme.px(6)
        Line { visible: text !== ""; text: root.end; size: PhoneLook.text.small; quiet: true; wrapMode: Text.NoWrap; anchors.verticalCenter: parent.verticalCenter }
        Chevron { visible: root.opens; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: area; x: -root.side; width: parent.width + 2 * root.side; height: parent.height; enabled: root.leads; onClicked: root.tapped() }
    Item { id: holder; anchors.fill: parent }
}
