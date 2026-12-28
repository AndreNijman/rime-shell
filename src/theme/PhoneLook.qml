pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// ─────────────────────────────────────────────────────────────────────────────
// PhoneLook: the phone's colours and typefaces, for the shell and for the apps
// that are processes of their own (it starts nothing: it only reads).
//
// Panels are one flat colour out of the picture's sky: no glass, no rim, no
// shadow. White is on, the surface's own colour is off. Rime's own picture has
// two sets, by night and by day; over any other picture they are the palette's.
// ─────────────────────────────────────────────────────────────────────────────
QtObject {
    id: root
    readonly property bool dark: Theme.background.hslLightness < 0.5
    // Rime's own picture, which comes in layers (src/mobile/wallpaper*.jpg).
    readonly property bool own: root._wall.endsWith("/src/mobile/wallpaper.jpg")
    property string _wall: ""
    readonly property FileView _choice: FileView {
        path: Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/wallpaper.json"
        blockLoading: true; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root._wall = JSON.parse(text()).currentWall ?? "" } catch (e) { } }      // half written: the rest is on its way
    }
    // The picture's file: "" sharp, "soft", or "front", what stands before the clock.
    function layer(name, ending) {
        const wall = root._wall
        if (wall === "") return ""
        return "file://" + (root.own ? wall.replace(/\.jpg$/, (name ? "-" + name : "") + (root.dark ? "-dark" : "") + (ending ?? ".jpg")) : wall)
    }

    readonly property color backdrop: !root.own ? Theme.background     : root.dark ? "#232a56" : "#2b66ad"
    readonly property color surface:  !root.own ? Theme.surfaceRaised  : root.dark ? "#363e71" : "#1c4a87"
    readonly property color raised:   !root.own ? Theme.surfaceHigh    : root.dark ? "#4c558f" : "#366fb3"
    readonly property color ink:      root.own ? "#ffffff" : Theme.textPrimary
    readonly property color second:   !root.own ? Theme.textSecondary  : root.dark ? "#c5cae8" : "#dce9f9"
    // On, and what is written on it.
    readonly property color lit:      root.own ? "#ffffff" : Theme.active
    readonly property color litInk:    root.own ? root.surface : Theme.onAccent

    // The one accent: the clock's minutes, the PIN's shapes, a ring's charge.
    readonly property color accent:   !root.own ? Theme.active : root.dark ? "#9ecaff" : "#b5dcff"

    // An app's own page: near black by night, light by day.
    readonly property color page:       !root.own ? Theme.background : root.dark ? "#0b0e17" : "#eff2f8"
    readonly property color group:      !root.own ? Theme.surfaceRaised : root.dark ? "#171c29" : "#ffffff"
    readonly property color pageRaised: !root.own ? Theme.surfaceHigh : root.dark ? "#232a3b" : "#e3e8f2"      // a second button, a field, the chosen tab
    readonly property color pageDivider: root.dark ? Qt.alpha(Theme.fixedLight, 0.07) : Qt.alpha(Theme.fixedDark, 0.08)
    readonly property color pageGood:   !root.own ? Theme.success : root.dark ? "#3ccf7d" : "#11874a"
    readonly property color pageWaiting: root.dark ? "#ffb02e" : "#a86400"      // something waits for an answer
    readonly property color pageInk:    !root.own ? Theme.textPrimary : root.dark ? "#f1f4fb" : "#131722"
    readonly property color pageSecond: !root.own ? Theme.textSecondary : root.dark ? "#97a2bb" : "#657089"
    readonly property color appAccent:    !root.own ? Theme.active : root.dark ? "#9ecaff" : "#1f5f9e"
    readonly property color appAccentInk: !root.own ? Theme.onAccent : root.dark ? "#0b2340" : "#ffffff"
    readonly property color iconGround:   !root.own ? Theme.surfaceHigh : root.dark ? "#212c42" : "#dfe9f5"

    // Figtree, one file a weight: Qt picks between files, not along a variable one.
    readonly property var _faces: ["Regular", "Medium", "SemiBold", "Bold", "ExtraBold"].map(w => _face.createObject(root, { source: Qt.resolvedUrl("../mobile/fonts/Figtree-" + w + ".ttf") }))
    readonly property Component _face: Component { FontLoader {} }
    readonly property string font: root._faces.every(f => f.status === FontLoader.Ready) ? root._faces[0].name : Theme.fontUi
    // Page titles: the wordmark's own letters.
    readonly property FontLoader _title: FontLoader { source: Qt.resolvedUrl("../mobile/fonts/ArchivoExpanded-SemiBold.ttf") }
    readonly property string titleFont: root._title.status === FontLoader.Ready ? root._title.name : root.font
}
