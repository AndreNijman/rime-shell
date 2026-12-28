pragma Singleton
import QtQuick
import "../../"
import "../../mobile"

// What Clock and Health are drawn in: the phone's own look there, the desktop's in a window on one.
QtObject {
    readonly property bool desk: Phone.desk
    readonly property color page:       desk ? Theme.background      : PhoneLook.page
    readonly property color group:      desk ? Theme.surfaceRaised   : PhoneLook.group
    readonly property color raised:     desk ? Theme.surfaceHigh     : PhoneLook.pageRaised      // a second button, a field
    readonly property color chosen:     desk ? Theme.surfaceSelected : PhoneLook.pageRaised
    readonly property color divider:    desk ? Theme.hairline        : PhoneLook.pageDivider
    readonly property color ink:        desk ? Theme.textPrimary     : PhoneLook.pageInk
    readonly property color second:     desk ? Theme.textSecondary   : PhoneLook.pageSecond
    readonly property color faint:      desk ? Theme.textTertiary    : Qt.alpha(PhoneLook.pageSecond, 0.45)     // a bar not chosen
    readonly property color accent:     desk ? Theme.active          : PhoneLook.appAccent
    readonly property color accentInk:  desk ? Theme.onAccent        : PhoneLook.appAccentInk
    readonly property color accentText: desk ? Theme.accentText      : PhoneLook.appAccent
    readonly property color iconGround: desk ? Theme.surfaceHigh     : PhoneLook.iconGround
    readonly property string font:      desk ? Theme.fontUi          : PhoneLook.font
    readonly property string numbers:   desk ? Theme.fontMono        : PhoneLook.font
    readonly property string title:     desk ? Theme.fontUi          : PhoneLook.titleFont
}
