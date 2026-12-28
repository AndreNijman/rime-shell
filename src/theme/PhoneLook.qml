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

    // An app's own page: a deep dusk indigo by night, paper by day.
    readonly property color page:       !root.own ? Theme.background : root.dark ? "#0c0f22" : "#fafafa"
    readonly property color group:      !root.own ? Theme.surfaceRaised : root.dark ? "#171b37" : "#eceef1"
    readonly property color pageRaised: !root.own ? Theme.surfaceRaised : root.dark ? "#171b37" : "#eceef1"    // the tab bar, a field, a block
    readonly property color pageHigh:   !root.own ? Theme.surfaceHigh : root.dark ? "#2a3059" : "#e2e5ea"      // a second button, a switch that is off, a slider's track
    readonly property color pageButton: !root.own ? Theme.active : root.dark ? "#ffffff" : "#1c4a87"           // the page's one main button, a switch that is on
    readonly property color pageButtonInk: !root.own ? Theme.onAccent : root.dark ? "#0c0f22" : "#ffffff"
    readonly property color pageDivider: !root.own ? Qt.alpha(Theme.textPrimary, 0.12) : root.dark ? "#262b4d" : "#dcdfe4"
    readonly property color pageGood:   !root.own ? Theme.success : root.dark ? "#3ccf7d" : "#11874a"
    readonly property color pageWaiting: root.dark ? "#ffb02e" : "#a86400"      // something waits for an answer
    readonly property color pageInk:    !root.own ? Theme.textPrimary : root.dark ? "#ffffff" : "#17191d"
    readonly property color pageSecond: !root.own ? Theme.textSecondary : root.dark ? "#b4bbdd" : "#5c636f"
    readonly property color night:       "#0c0f22"      // a terminal by day: programs pick their colours for the dark
    readonly property color appAccent:    !root.own ? Theme.active : root.dark ? "#ffb48f" : "#1c4a87"
    readonly property color appAccentInk: !root.own ? Theme.onAccent : root.dark ? "#0c0f22" : "#ffffff"
    readonly property color iconGround:   !root.own ? Theme.surfaceHigh : root.dark ? "#212c42" : "#dfe9f5"
    readonly property color pageBar:      !root.own ? Theme.textTertiary : root.dark ? "#3b4274" : "#c3c8d0"      // a chart's bar that is not the chosen one

    // Figtree, one file a weight: Qt picks between files, not along a variable one.
    readonly property var _faces: ["Regular", "Medium", "SemiBold", "Bold", "ExtraBold"].map(w => _face.createObject(root, { source: Qt.resolvedUrl("../mobile/fonts/Figtree-" + w + ".ttf") }))
    readonly property Component _face: Component { FontLoader {} }
    readonly property string font: root._faces.every(f => f.status === FontLoader.Ready) ? root._faces[0].name : Theme.fontUi
    // Page titles: the wordmark's own letters.
    readonly property FontLoader _title: FontLoader { source: Qt.resolvedUrl("../mobile/fonts/ArchivoExpanded-SemiBold.ttf") }
    readonly property string titleFont: root._title.status === FontLoader.Ready ? root._title.name : root.font
}
