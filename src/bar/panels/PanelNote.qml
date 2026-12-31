import QtQuick
import "../"
import "../../"

// A few words where a list would be, or under something: `big` stands alone in
// the middle, otherwise a line of small print.
BarPart {
    id: root
    property string text: ""
    property bool   big: false
    property bool   warns: false
    property bool   busy: false
    // For one that comes while the panel is open.
    function soften() { soft.restart() }
    NumberAnimation { id: soft; target: words; property: "opacity"; from: 0; to: 1; duration: Motion.fadeIn }
    implicitHeight: words.implicitHeight + (root.big ? 2 * root.theme.px(26) : 0) + (root.busy ? root.theme.px(26) : 0)
    height: implicitHeight
    PanelBusy { running: root.busy; anchors.horizontalCenter: parent.horizontalCenter; y: root.theme.px(20) }
    BarText {
        id: words
        x: root.theme.px(4); y: (root.big ? root.theme.px(26) : 0) + (root.busy ? root.theme.px(26) : 0)
        width: parent.width - 2 * x
        k: root.k; text: root.text; textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        horizontalAlignment: root.big ? Text.AlignHCenter : Text.AlignLeft
        font.pixelSize: root.big ? root.theme.fs(13) : root.theme.fs(12); font.weight: Font.Normal
        color: root.warns ? Theme.danger : Theme.textSecondary
        Accessible.role: root.warns ? Accessible.AlertMessage : Accessible.StaticText
        Accessible.name: root.text
    }
}
