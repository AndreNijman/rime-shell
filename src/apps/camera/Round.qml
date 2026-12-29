import QtQuick
import "../../"
import "../../mobile"
import "../kit"

// A round button with a symbol, which stands up when the phone lies on its side.
// Over a picture it is `solid`; `on` turns it white.
PillButton {
    property bool on_: false
    property bool solid: false
    property int turn: 0
    plain: false
    width: height; height: theme.px(52); rotation: -turn
    fill: on_ ? PhoneLook.pageButton : solid ? PhoneLook.pageRaised : "transparent"
    ink: on_ ? PhoneLook.pageButtonInk : PhoneLook.pageInk
    Behavior on rotation { enabled: !Motion.reduced; Soft { duration: Motion.softSwitch } }
}
