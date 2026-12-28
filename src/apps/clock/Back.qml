import QtQuick
import "../../"
import "../../mobile"
import "../kit"

// The way back from a page that lies over another, on a phone.
PillButton {
    x: theme.px(PhoneLook.edge); y: theme.px(PhoneLook.tight); width: height; height: theme.px(52)
    outlined: true; glyph: "back"; name: "Back"
}
