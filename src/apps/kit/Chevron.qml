import QtQuick
import "../../"
import "../../mobile"

// Only where a page opens.
// The empty side of its square hangs out past what it ends.
Symbol { glyph: "next"; size: 18; color: PhoneLook.pageSecond; transform: Translate { x: Phone.theme.px(5) } }
