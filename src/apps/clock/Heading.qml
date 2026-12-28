import QtQuick
import "../../mobile"

// The name of a page, as a phone has it: at the top, with air above.
Words {
    x: Phone.theme.px(22); y: Phone.theme.px(46); width: parent.width - 2 * x
    size: 31; strong: true
    Accessible.role: Accessible.Heading; Accessible.name: text
}
