import QtQuick
import "../../"
import "../../mobile"
import "../kit"

// A button of these apps: the page's main one, filled, or a second one beside it. The phone's own there, and one for a
// mouse and a keyboard in a window.
Loader {
    id: root
    property bool main: false
    property string label: ""
    property string name: root.label    // what a screen reader says
    property string glyph: ""
    property color ink: root.main ? Look.mainInk : Look.ink
    signal tapped()
    height: Phone.theme.px(Phone.desk ? 52 : 60)
    sourceComponent: Phone.desk ? click : pill
    Component { id: pill; PillButton { strong: root.main; outlined: !root.main; label: root.label; name: root.name; glyph: root.glyph; onTapped: root.tapped() } }
    Component { id: click; TouchButton { fill: root.main ? Look.main : Look.raised; ink: root.ink; label: root.label; name: root.name; glyph: root.glyph; onTapped: root.tapped() } }
}
