pragma Singleton
import QtQuick
import "../../"
import "../../mobile"

// What Clock and Health are drawn in: the phone's own look there, the desktop's in a window on one.
QtObject {
    readonly property bool desk: Phone.desk
    readonly property color page:       desk ? Theme.background      : PhoneLook.page
    readonly property color group:      desk ? Theme.surfaceRaised   : PhoneLook.pageRaised      // the tab bar, a card
    readonly property color field:      desk ? Theme.surfaceHigh     : PhoneLook.pageRaised
    readonly property color raised:     desk ? Theme.surfaceHigh     : PhoneLook.pageHigh        // a second button
    readonly property color chosen:     desk ? Theme.surfaceSelected : PhoneLook.pageHigh
    readonly property color divider:    desk ? Theme.hairline        : PhoneLook.pageDivider
    readonly property color ink:        desk ? Theme.textPrimary     : PhoneLook.pageInk
    readonly property color second:     desk ? Theme.textSecondary   : PhoneLook.pageSecond
    readonly property color faint:      desk ? Theme.textTertiary    : Qt.alpha(PhoneLook.pageSecond, 0.35)     // a bar not chosen
    readonly property color accent:     desk ? Theme.active          : PhoneLook.appAccent
    readonly property color accentText: desk ? Theme.accentText      : PhoneLook.appAccent
    readonly property color main:       desk ? Theme.active          : PhoneLook.pageButton      // the one filled button, a switch that is on
    readonly property color mainInk:    desk ? Theme.onAccent        : PhoneLook.pageButtonInk
    readonly property color knob:       desk ? Theme.textSecondary   : Theme.fixedLight          // of a switch that is off
    readonly property string font:      desk ? Theme.fontUi          : PhoneLook.font
    readonly property string numbers:   desk ? Theme.fontMono        : PhoneLook.font
    readonly property string title:     desk ? Theme.fontUi          : PhoneLook.titleFont
}
