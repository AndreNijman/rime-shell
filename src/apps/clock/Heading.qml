import QtQuick
import "../../"
import "../../mobile"

// The name of a page, as a phone has it: at the top, with air above.
Words {
    x: Phone.theme.px(PhoneLook.margin); y: Phone.theme.px(46); width: parent.width - 2 * x
    size: 31; strong: true; font.family: Look.title; font.letterSpacing: Phone.desk ? 0 : -0.02 * font.pixelSize
    Accessible.role: Accessible.Heading; Accessible.name: text
}
