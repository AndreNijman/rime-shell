pragma Singleton
import QtQuick
import "."

QtObject {
    // ── Bindings to Modular Singletons ────────────────────────────────────────
    // Note: property alias cannot point to other singletons, so we use direct bindings.
    
    // Colors
    property color background: Colors.background
    property color active:     Colors.active
    property color text:       Colors.text
    property color subtext:    Colors.subtext
    property color icon:       Colors.icon
    property color border:     Colors.border
    property color iconFont:   Colors.iconFont

    // Status and fixed-contrast tokens. Mirrored here because every call site in
    // the tree reads Theme.*, so exposing these on Colors alone would have left
    // the shell reading two different singletons for its colours.
    property color danger:    Colors.danger
    property color warning:   Colors.warning
    property color success:   Colors.success
    property color info:      Colors.info
    property color attention: Colors.attention

    property color fixedLight: Colors.fixedLight
    property color fixedDark:  Colors.fixedDark
    readonly property color fixedBlack: Colors.fixedBlack

    // True while the palette's surface is dark. Read it to choose a treatment,
    // never to choose a colour — a call site that branches on it is writing a
    // second palette next to this one.
    readonly property bool darkSurface: Colors.darkSurface

    // The readable foreground for a glyph or label drawn ON a status fill.
    function onStatus(fill) { return Colors.onStatus(fill) }
    // …and a status colour on a light or dark ground that is not the palette's.
    function statusOn(kind, light) { return Colors.statusOn(kind, light) }

    // Surface and text roles (Colors.qml, roles.js). Prefer these to the raw
    // palette colours and to any Qt.rgba(1, 1, 1, α): they follow the scheme.
    readonly property color surfaceBase:       Colors.surfaceBase
    readonly property color surfaceRaised:     Colors.surfaceRaised
    readonly property color surfaceOverlay:    Colors.surfaceOverlay
    readonly property color surfaceHigh:       Colors.surfaceHigh
    readonly property color surfaceSelected:   Colors.surfaceSelected
    readonly property color surfaceOnSelected: Colors.surfaceOnSelected   // a control's fill on a selected surface
    readonly property color accentContainer:   Colors.accentContainer
    readonly property color textOnAccentContainer: Colors.textOnAccentContainer   // see Colors.qml: why not onAccentContainer
    readonly property color accentText:        Colors.accentText
    readonly property color onAccent:          Colors.onAccent
    readonly property var   customPalette:     Colors.customPalette
    readonly property bool  hasCustomPalette:  Colors.hasCustomPalette
    function setCustomColor(key, hex) { Colors.setCustomColor(key, hex) }
    function resetCustomColor(key)    { Colors.resetCustomColor(key) }
    function clearCustomPalette()     { Colors.clearCustomPalette() }
    readonly property color outlineSoft:       Colors.outlineSoft
    readonly property color outlineStrong:     Colors.outlineStrong
    readonly property color hairline:          Colors.hairline
    readonly property color textPrimary:       Colors.textPrimary
    readonly property color textSecondary:     Colors.textSecondary
    readonly property color textTertiary:      Colors.textTertiary
    readonly property color iconDefault:       Colors.iconDefault
    readonly property color iconActive:        Colors.iconActive
    function surfaceHover(c)   { return Colors.surfaceHover(c) }
    function surfacePressed(c) { return Colors.surfacePressed(c) }

    // Font families (brief §C.4). The UI face is fontconfig's sans alias
    // (Noto Sans on the image); icons name their font instead of relying on
    // fallback, which is why glyph weights differed across the bar.
    readonly property string fontUi:   "sans-serif"
    readonly property string fontMono: "JetBrains Mono"
    readonly property string fontIcon: "JetBrainsMono Nerd Font"

    property color dangerFill:      Colors.dangerFill
    property color dangerFillHover: Colors.dangerFillHover

    property color wsBackground: Colors.wsBackground
    property color wsActive:     Colors.wsActive
    property color wsOccupied:   Colors.wsOccupied
    property color wsEmpty:      Colors.wsEmpty
    property color wsOverlay:    Colors.wsOverlay
    property color wsUrgent:     Colors.wsUrgent

    // ── Scaling ───────────────────────────────────────────────────────────────
    // fs() scales a font size that was calibrated against 1080p. Call it instead
    // of writing a literal: `font.pixelSize: Theme.fs(12)`. px() is the same for
    // geometry written at a call site rather than defined as a token here.
    readonly property real scale: Metrics.scale

    function fs(v) { return Metrics.fs(v) }
    function px(v) { return Metrics.px(v) }

    // ── Per-output sizing (P1-040) ────────────────────────────────────────────
    // `scale`, `fs()` and `px()` above are the REFERENCE output's, and nothing
    // in the shell lays out at them any more. A surface takes its own output's
    // set:
    //
    //     readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForScreen(root.screen) }
    //     readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    //
    // and reads `theme.px(...)` for sizes while still reading `Theme.<colour>`
    // for colours, because a palette belongs to the shell rather than to a
    // monitor — the split is visible at every call site rather than hidden.
    // tests/check-scale-tokens.sh asserts that no file outside src/theme reads
    // a size through this singleton, with one written-out exception.
    //
    // The policy — the breakpoint table, and the manual override that outranks
    // it — lives in theme/OutputScale.qml and is the same policy that produced
    // `scale` above, so a per-output surface and the reference set can never be
    // answering two different questions.
    function factorForScreen(screen) { return OutputScale.factorForScreen(screen) }
    function factorForHeight(h)      { return OutputScale.factorForHeight(h) }
    function factorForSize(w, h)     { return OutputScale.factorForSize(w, h) }


    // Metrics
    property bool barEnabled: Metrics.barEnabled
    
    property int borderWidth:   Metrics.borderWidth
    property int cornerRadius:  Metrics.cornerRadius
    property int notchRadius:   Metrics.notchRadius
    property int notchHeight:   Metrics.notchHeight
    property int exclusionGap:  Metrics.exclusionGap
    property int spacing:       Metrics.spacing

    property int notchPadding:           Metrics.notchPadding
    property int notchHorizontalPadding: Metrics.notchHorizontalPadding
    property int notchVerticalPadding:   Metrics.notchVerticalPadding
    property int notchSideMargin:        Metrics.notchSideMargin

    property int lNotchMinWidth: Metrics.lNotchMinWidth
    property int lNotchMaxWidth: Metrics.lNotchMaxWidth
    property int cNotchMinWidth: Metrics.cNotchMinWidth
    property int cNotchMaxWidth: Metrics.cNotchMaxWidth
    property int rNotchMinWidth: Metrics.rNotchMinWidth
    property int rNotchMaxWidth: Metrics.rNotchMaxWidth

    property int dashboardWidth:  Metrics.dashboardWidth
    property int dashboardHeight: Metrics.dashboardHeight

    property int notificationsWidth: Metrics.notificationsWidth
    property int notificationToastWidth: Metrics.notificationToastWidth
    property int networkPopupWidth:  Metrics.networkPopupWidth
    property int batteryPopupWidth:  Metrics.batteryPopupWidth

    property int popupMinWidth:   Metrics.popupMinWidth
    property int popupMaxWidth:   Metrics.popupMaxWidth
    property int popupMinHeight:   Metrics.popupMinHeight
    property int popupMaxHeight:  Metrics.popupMaxHeight
    property int popupPadding:     Metrics.popupPadding

    property int wsDotSize:     Metrics.wsDotSize
    property int wsActiveWidth: Metrics.wsActiveWidth
    property int wsSpacing:     Metrics.wsSpacing
    property int wsPadding:     Metrics.wsPadding
    property int wsRadius:      Metrics.wsRadius

    property int animDuration: Metrics.animDuration
}
