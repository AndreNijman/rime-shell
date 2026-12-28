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

    // Over another picture by night: a palette's near-greys take the picture's own hue.
    function hued(c) {
        return !root.dark || c.hslSaturation >= 0.2 || Theme.active.hslHue < 0 ? c : Qt.hsla(Theme.active.hslHue, 0.35, c.hslLightness, c.a)
    }

    readonly property color backdrop: !root.own ? root.hued(Theme.background) : root.dark ? "#232a56" : "#2b66ad"
    readonly property color surface:  !root.own ? root.hued(Theme.surfaceRaised) : root.dark ? "#363e71" : "#1c4a87"
    readonly property color raised:   !root.own ? root.hued(Theme.surfaceHigh) : root.dark ? "#4c558f" : "#366fb3"
    readonly property color ink:      root.own ? "#ffffff" : Theme.textPrimary
    readonly property color second:   !root.own ? Theme.textSecondary  : root.dark ? "#c5cae8" : "#dce9f9"
    // On, and what is written on it.
    readonly property color lit:      root.own || root.dark ? "#ffffff" : Theme.active
    readonly property color litInk:    root.own || root.dark ? root.surface : Theme.onAccent

    // The one accent: the clock's minutes, the PIN's shapes, a ring's charge: the photo's
    // own sunset by night.
    readonly property color accent:   !root.own ? Theme.active : root.dark ? "#ffb48f" : "#cfe6ff"

    readonly property color unread:   "#ff4d61"       // something has not been read

    // An app's own page: the photo's night, deeper than the shell's own
    // panels, and paper by day. Rows stand on it
    // with a line between them, not in cards.
    readonly property color page:        !root.own ? root.hued(Theme.background) : root.dark ? "#0c0f22" : "#fafafa"
    readonly property color pageRaised:  !root.own ? root.hued(Theme.surfaceRaised) : root.dark ? "#171b37" : "#eceef1"      // the tab bar, a field, a block
    readonly property color pageHigh:    !root.own ? root.hued(Theme.surfaceHigh) : root.dark ? "#2a3059" : "#e2e5ea"      // a second button, a switch that is off, a slider's track
    readonly property color pageDivider: !root.own ? Theme.outlineSoft    : root.dark ? "#262b4d" : "#dcdfe4"
    readonly property color pageInk:     !root.own ? Theme.textPrimary    : root.dark ? "#ffffff" : "#17191d"
    readonly property color pageSecond:  !root.own ? Theme.textSecondary  : root.dark ? "#b4bbdd" : "#5c636f"
    readonly property color pageButton:  root.dark ? "#ffffff" : !root.own ? Theme.active : "#1c4a87"      // the page's one filled button, a switch that is on
    readonly property color pageButtonInk: root.dark ? root.page : !root.own ? Theme.onAccent : "#ffffff"
    readonly property color appAccent:   !root.own ? Theme.active         : root.dark ? "#ffb48f" : "#1c4a87"
    readonly property color pageWaiting: root.dark ? "#ffb02e" : "#a86400"      // something waits for an answer
    readonly property color night:       "#0c0f22"      // a terminal by day: programs pick their colours for the dark
    readonly property color appAccentInk: !root.own ? Theme.onAccent : root.dark ? "#0c0f22" : "#ffffff"
    readonly property color iconGround:   !root.own ? Theme.surfaceHigh : root.dark ? "#212c42" : "#dfe9f5"
    readonly property color pageBar:      !root.own ? Theme.textTertiary : root.dark ? "#3b4274" : "#c3c8d0"      // a chart's bar that is not the chosen one

    // Letters on a colour taken from a picture, always a dark one, and what dims
    // the screen behind a sheet.
    readonly property color overArt: "#ffffff"
    readonly property color veil:    "#000000"

    // The same roles by the same names, for what is on a panel here and on a page there.
    readonly property var panel: ({ ink: root.ink, second: root.second, off: root.raised, on: root.lit, inkOn: root.litInk, strong: root.ink })
    readonly property var paper: ({ ink: root.pageInk, second: root.pageSecond, off: root.pageHigh, on: root.pageButton, inkOn: root.pageButtonInk, strong: root.appAccent })
    // As paper, on a page that has no blocks: rows with a line between them.
    readonly property var plain: Object.assign({ flat: true }, root.paper)

    // Figtree, one file a weight: Qt picks between files, not along a variable one.
    readonly property var _faces: ["Regular", "Medium", "SemiBold", "Bold", "ExtraBold"].map(w => _face.createObject(root, { source: Qt.resolvedUrl("../mobile/fonts/Figtree-" + w + ".ttf") }))
    readonly property Component _face: Component { FontLoader {} }
    readonly property string font: root._faces.every(f => f.status === FontLoader.Ready) ? root._faces[0].name : Theme.fontUi
    // Page titles: the wordmark's own letters.
    readonly property FontLoader _title: FontLoader { source: Qt.resolvedUrl("../mobile/fonts/ArchivoExpanded-SemiBold.ttf") }
    readonly property string titleFont: root._title.status === FontLoader.Ready ? root._title.name : root.font

    // ── Sizes ───────────────────────────────────────────────────────────────
    // In the phone's unit, for a theme's px() and fs(); here and not where they
    // are used, so that a change of look is made once.
    readonly property int margin: 22        // from the side of the screen to what is on it
    // Corners. What is round all the way has half its height instead.
    readonly property var corner: ({
        inner: 10,          // inside another shape, and a key
        chip: 12,           // a word above the keyboard
        control: 14,        // a button, a field, a block on an app's page
        row: 16,            // a row while it is pressed
        bubble: 18,
        answer: 20,         // a large button on a card
        hit: 22,            // the best match in the search
        card: 24,           // a notification
        group: 26,          // a card on a desk
        ring: 30,           // what rings
        cover: 32,          // a player, an app in the switcher
        tile: 33            // a switch in Controls
    })
    // Text.
    readonly property var text: ({
        least: 11, mark: 11.5, tag: 12, count: 12.5,        // in or on something small
        label: 13, state: 13.5,                             // under an icon, a switch's state
        small: 14, detail: 14.5, plain: 15,                 // what stands under or beside a row
        name: 15.5, entry: 16, row: 16.5, strong: 17,       // a row, and what is typed
        lead: 18, button: 19, folder: 20, title: 21,        // the head of a card or a sheet
        head: 22, cover: 24, big: 30, page: 31, digit: 35
    })
}
