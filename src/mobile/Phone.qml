pragma Singleton
import QtQuick
import Quickshell
import "../"
import "../services"

// ─────────────────────────────────────────────────────────────────────────────
// Phone — the size tokens of the phone's own screen.
//
// The same table as every desktop surface (theme/ThemeSet.qml), at a factor
// taken from WIDTH. The desktop's factor comes from an output's height, because
// its pixels are roughly the size a desk monitor's are; a phone's are three
// times smaller, and what a finger needs is a share of the screen it is on. 411
// is the width of a Pixel 7a in density-independent pixels (1080 px at 420 dpi),
// so theme.px(48) is a 48 dp target there. It is measured in logical pixels, so
// a compositor scale of 1, 2 or 2.625 gives the same size on the glass.
//
//     readonly property ThemeSet theme: Phone.theme
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    // The phone has one panel. With a monitor plugged in, the panel is the
    // portrait one; the shell stays there.
    readonly property var screen: {
        // Without an output Qt makes one up, with no name.
        const all = Quickshell.screens.filter(s => s.name !== "")
        for (const s of all)
            if (s.height > s.width) return s
        return all.length > 0 ? all[0] : null
    }
    // The output can go and come back while the phone runs (a sleep that changes the
    // console). The compositor closes for good what is on it as it goes, so every
    // window of the shell leaves with it and is made anew; the stage last, as it
    // belongs over the strips.
    readonly property bool here: root.screen !== null
    property bool settled: true
    onHereChanged: { root.settled = root.settled && root.here; if (root.here) Qt.callLater(() => root.settled = root.here) }
    // The size stays meanwhile, or everything would be laid out twice for nothing.
    readonly property var _was: ({ w: 1080, h: 2400 })
    // An app of the phone's on a desktop (its launcher says so): an ordinary window, at the desktop's own sizes, with a
    // mouse and a keyboard.
    readonly property bool desk: Quickshell.env("RIME_DESK") === "1"
    readonly property bool portrait: root.screen !== null && root.screen.height > root.screen.width
    readonly property real width:  { if (root.screen) root._was.w = root.screen.width; return root._was.w }
    readonly property real height: { if (root.screen) root._was.h = root.screen.height; return root._was.h }

    // Panel pixels in one of the shell's units: a picture is read at that many times
    // the size it is laid out at, or it is enlarged and soft. The compositor tells
    // the screen only a whole number.
    readonly property real fine: !root.screen || root.screen.devicePixelRatio <= 1 ? 1 : root.desk ? root.screen.devicePixelRatio : SettingsService.appScale
    function pixels(w, h) { return Qt.size(Math.max(1, Math.round(w * root.fine)), Math.max(1, Math.round(h * root.fine))) }

    readonly property ThemeSet theme: ThemeSet { scale: root.desk ? Theme.factorForScreen(root.screen) : Math.min(root.width, root.height) / 411 }

    // No GPU: the processor draws, with Qt's own painter (bin/rime-shell-mobile).
    // There are no shaders then.
    readonly property bool painted: Quickshell.env("QT_QUICK_BACKEND") === "software"

    // The smallest thing a finger is asked to hit.
    readonly property int touch: root.theme.px(48)
    // The status bar clears the front camera's hole.
    readonly property int statusHeight: root.theme.px(40)
    readonly property int lip:          root.theme.px(28)
    readonly property int navHeight:    SettingsService.navButtons ? root.theme.px(68) : root.lip
    readonly property int navFade:      root.theme.px(14)       // over the app's last lines (MobileNavBar)
    // Whether a swipe in from that edge is Back. The buttons have their own.
    readonly property bool backLeft:  SettingsService.backLeft && !SettingsService.navButtons
    readonly property bool backRight: SettingsService.backRight && !SettingsService.navButtons
    // The side edges a swipe back starts in, and how far in its arrow comes.
    readonly property int backZone:  root.theme.px(SettingsService.backEdge)
    readonly property int backReach: root.theme.px(56)
    // Content clear of the panel's rounded corners.
    readonly property int edge: root.theme.px(20)
}
