pragma Singleton
import QtQuick
import "../../"
import "../../mobile"

// What Clock and Health are drawn in: the phone's own look there, the desktop's in a window on one.
QtObject {
    readonly property bool desk: Phone.desk
    // On a phone: grey steps and white, and one coloured block for what matters most on the page.
    readonly property color page:       desk ? Theme.background      : PhoneLook.page
    readonly property color group:      desk ? Theme.surfaceRaised   : PhoneLook.surface         // a card, a field
    readonly property color field:      desk ? Theme.surfaceHigh     : PhoneLook.surface
    readonly property color raised:     desk ? Theme.surfaceHigh     : PhoneLook.raised          // something on a card
    readonly property color chosen:     desk ? Theme.surfaceSelected : PhoneLook.raised
    readonly property color divider:    desk ? Theme.hairline        : PhoneLook.pageDivider
    readonly property color outline:    desk ? Theme.hairline        : PhoneLook.outline         // of a second button
    readonly property color ink:        desk ? Theme.textPrimary     : PhoneLook.pageInk
    readonly property color second:     desk ? Theme.textSecondary   : PhoneLook.pageSecond
    readonly property color faint:      desk ? Theme.textTertiary    : PhoneLook.pageBar         // a bar not chosen
    readonly property color accent:     desk ? Theme.active          : PhoneLook.pageInk
    readonly property color accentText: desk ? Theme.accentText      : PhoneLook.pageInk
    readonly property color main:       desk ? Theme.active          : PhoneLook.lit             // the one filled button, a switch that is on
    readonly property color mainInk:    desk ? Theme.onAccent        : PhoneLook.litInk
    readonly property color off:        desk ? Theme.surfaceSelected : PhoneLook.switchOff      // a switch that is off
    readonly property color knob:       desk ? Theme.textSecondary   : PhoneLook.navLit         // of that one
    readonly property color block:       desk ? Theme.surfaceRaised  : PhoneLook.block
    readonly property color blockInk:    desk ? Theme.textPrimary    : PhoneLook.blockInk
    readonly property color blockSecond: desk ? Theme.textSecondary  : PhoneLook.blockSecond
    readonly property color blockBar:    desk ? Theme.textTertiary   : Qt.alpha(PhoneLook.blockInk, 0.26)
    // The bar of an app's parts; the open one is a pill of its own.
    readonly property color nav:       desk ? Theme.surfaceRaised   : PhoneLook.nav
    readonly property color navInk:    desk ? Theme.textSecondary   : PhoneLook.navInk
    readonly property color navLit:    desk ? Theme.active          : PhoneLook.navLit
    readonly property color navLitInk:  desk ? Theme.onAccent        : PhoneLook.navLitInk
    readonly property string font:      desk ? Theme.fontUi          : PhoneLook.font
    readonly property string numbers:   desk ? Theme.fontMono        : PhoneLook.font
}
