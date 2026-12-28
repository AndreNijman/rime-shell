import QtQuick
import "../../mobile"

// The name of a page, as a phone has it: at the top, with air above.
Words {
    x: Phone.theme.px(22); y: Phone.theme.px(Phone.desk ? 46 : 44); width: parent.width - 2 * x
    size: Phone.desk ? 31 : 32; strong: true; font.letterSpacing: Phone.desk ? 0 : -0.02 * Phone.theme.fs(size)
    Accessible.role: Accessible.Heading; Accessible.name: text
}
