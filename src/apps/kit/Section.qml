import QtQuick
import "../../mobile"

// The words over a Group: nearer to it than to what is above.
Item {
    property alias text: words.text
    implicitHeight: words.height + Phone.theme.px(7)
    Accessible.role: Accessible.Heading; Accessible.name: words.text
    Line { id: words; x: Phone.theme.px(8); y: Phone.theme.px(11); width: parent.width - 2 * x; size: 14.5; strong: true; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
}
