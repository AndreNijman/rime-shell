import QtQuick
import "../../"
import "../../mobile"

// A button of these apps: the page's main one, filled, or a second one beside it.
TouchButton {
    property bool main: false
    height: theme.px(Phone.desk ? 52 : 54)
    radius: Phone.desk ? height / 2 : theme.px(PhoneLook.corner.control)
    fill: main ? Look.main : Look.raised; ink: main ? Look.mainInk : Look.ink
}
