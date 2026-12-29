pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// ─────────────────────────────────────────────────────────────────────────────
// PhoneLook: the phone's colours, sizes and typeface, for the shell and for the
// apps that are processes of their own (it starts nothing: it only reads).
//
// Everything is charcoal and white, or pale grey and white, and pictures carry
// the colour. White (ink by day) is on, chosen, or the main action; the rest is a
// step of grey. At most ONE coloured block stands on a screen, for what matters
// most on it (`block`). Everything is solid: no glass, no glow, no shadows.
//
// Only `block` follows the wallpaper, and only over a picture that isn't Rime's.
// ─────────────────────────────────────────────────────────────────────────────
QtObject {
    id: root
    readonly property bool dark: root.always || Theme.background.hslLightness < 0.5
    // An app that is dark whatever the hour sets this, in its own process: round a picture, a pale page changes how it looks.
    property bool always: false
    // Rime's own picture, which comes in layers (src/mobile/wallpaper*.jpg).
    readonly property bool own: root._wall.endsWith("/src/mobile/wallpaper.jpg")
    property string _wall: ""
    readonly property FileView _choice: FileView {
        path: Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/wallpaper.json"
        blockLoading: true; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root._wall = JSON.parse(text()).currentWall ?? "" } catch (e) { } }      // half written: the rest is on its way
    }
    // The picture's file: "" for all of it, or "front", what stands before the clock.
    function layer(name, ending) {
        const wall = root._wall
        if (wall === "") return ""
        return "file://" + (root.own ? wall.replace(/\.jpg$/, (name ? "-" + name : "") + (root.dark ? "-dark" : "") + (ending ?? ".jpg")) : wall)
    }

    readonly property color backdrop: root.dark ? "#0b0b0b" : "#dfdcd5"      // behind Controls
    readonly property color surface:  root.dark ? "#222222" : "#ffffff"      // a card, a tile that is off, a PIN key
    readonly property color raised:   root.dark ? "#343434" : "#e9e6df"      // something on a card
    readonly property color ink:      root.dark ? "#ffffff" : "#1d1c1a"
    readonly property color second:   root.dark ? "#a3a3a3" : "#615d56"
    // Round a button that is not filled. Too faint to say anything by itself: what is in it is in ink.
    readonly property color outline:  root.dark ? "#4a4a4a" : "#c6c1b7"
    // On, chosen, the main button, and what is written on it.
    readonly property color lit:      root.dark ? "#ffffff" : "#1d1c1a"
    readonly property color litInk:   root.dark ? "#151515" : "#ffffff"

    // The dock and a tab bar: dark by day too, what is on it white, the chosen one a white pill.
    readonly property color nav:       root.dark ? "#080808" : "#1d1c1a"
    readonly property color navInk:    "#ffffff"
    readonly property color navLit:    "#ffffff"
    readonly property color navLitInk: "#151515"
    readonly property color placeholder: "#615d56"      // on that white, before anything is written

    // An app's own page, and the list of them.
    readonly property color page:          root.dark ? "#151515" : "#eeece7"
    readonly property color pageRaised:    root.surface       // a group of rows, a field
    readonly property color pageHigh:      root.raised        // a second button on it, a slider's track
    readonly property color switchOff:     root.dark ? "#343434" : "#cdc8be"
    readonly property color pageTab:       root.dark ? "#343434" : "#dad6cd"      // a chosen day that is not today
    readonly property color pageDivider:   root.dark ? "#323232" : "#e9e6df"
    readonly property color pageInk:       root.ink
    readonly property color pageSecond:    root.second
    readonly property color pageButton:    root.lit
    readonly property color pageButtonInk: root.litInk
    readonly property color pageBar:       root.dark ? "#343434" : "#c6c1b7"      // a chart's bar that is not the chosen one

    // The one coloured block. Its buttons are filled with blockInk, or have a line of it.
    readonly property color block:       root.own ? "#ffb48f" : root._blockOf(Theme.active)
    readonly property color blockInk:    "#1c1310"
    readonly property color blockSecond: root.own ? "#6b4636" : Qt.alpha(root.blockInk, 0.68)
    // The two cards behind the front one of a stack.
    readonly property color stack2: root.dark ? "#8f6a58" : "#f3cdb9"
    readonly property color stack3: root.dark ? "#4b3b34" : "#ecdcd3"

    // The keyboard's letters, and its other keys.
    readonly property color keyGround: root.dark ? "#0b0b0b" : "#e4e1d9"
    readonly property color key:      root.dark ? "#2e2e2e" : "#ffffff"
    readonly property color keyOther: root.dark ? "#1d1d1d" : "#cfcac0"

    readonly property color iconGround: root.dark ? "#262626" : "#ffffff"
    readonly property color icon:       root.dark ? "#ffffff" : "#1d1c1a"

    // Over the wallpaper, the same by day: words, a notification on the lock screen, one that pops down.
    readonly property color overPicture: "#ffffff"
    readonly property color wordEdge:    "#59000000"     // round small words there
    readonly property color lockNote:    "#1b1b1b"
    readonly property color notice:      "#2d2d2d"
    readonly property color noticeHigh:  "#454545"      // something on that

    // A colour's hue at one lightness and strength (OKLCH 0.78, 0.11), so that the
    // same dark ink reads on it. A near-grey has no hue worth the name.
    function _blockOf(c) {
        const lin = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        const r = lin(c.r), g = lin(c.g), b = lin(c.b)
        const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        const x = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, y = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        const chroma = Math.hypot(x, y)
        if (chroma < 0.03) return "#ffb48f"
        const A = 0.11 * x / chroma, B = 0.11 * y / chroma
        const L = Math.pow(0.78 + 0.3963377774 * A + 0.2158037573 * B, 3), M = Math.pow(0.78 - 0.1055613458 * A - 0.0638541728 * B, 3), S = Math.pow(0.78 - 0.0894841775 * A - 1.2914855480 * B, 3)
        const out = v => { v = Math.max(0, Math.min(1, v)); return v <= 0.0031308 ? 12.92 * v : 1.055 * Math.pow(v, 1 / 2.4) - 0.055 }
        return Qt.rgba(out(4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S), out(-1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S), out(-0.0041960863 * L - 0.7034186147 * M + 1.7076147010 * S), 1)
    }

    readonly property color night:   "#151515"      // a terminal by day: programs pick their colours for the dark
    // Letters on a colour taken from a picture, always a dark one, and what dims
    // the screen behind a sheet.
    readonly property color overArt: "#ffffff"
    readonly property color veil:    "#000000"

    // The same roles by the same names, for what is on a panel here, on a page
    // there, or in the dark whatever the hour.
    readonly property var panel: ({ ink: root.ink, second: root.second, off: root.raised, on: root.lit, inkOn: root.litInk, strong: root.ink })
    readonly property var paper: root.panel
    readonly property var plain: Object.assign({ flat: true }, root.paper)      // on a page that has no groups
    readonly property var dusk:  ({ ink: "#ffffff", second: "#a3a3a3", off: "#343434", on: "#ffffff", inkOn: "#151515", strong: "#ffffff" })

    // Figtree, one file a weight: Qt picks between files, not along a variable one.
    // They are called "Rime Figtree" inside: Qt goes by the name, not the file, and
    // took a system's own Figtree for them. That one is variable, its letters made
    // of pieces that overlap, and Qt leaves a notch where they do (h and n).
    readonly property var _faces: ["Regular", "Medium", "SemiBold"].map(w => _face.createObject(root, { source: Qt.resolvedUrl("../mobile/fonts/Figtree-" + w + ".ttf") }))
    readonly property Component _face: Component { FontLoader {} }
    readonly property string font: root._faces.every(f => f.status === FontLoader.Ready) ? root._faces[0].name : Theme.fontUi

    // ── Sizes ───────────────────────────────────────────────────────────────
    // In the phone's unit, for a theme's px() and fs(); here and not where they
    // are used, so that a change of look is made once.
    readonly property int edge: 12          // from the side of the screen to a card
    readonly property int inset: 22         // to words that stand on the page
    readonly property int pad: 20           // inside a card
    readonly property int gap: 10           // between cards
    readonly property int tight: 6          // between a line and its second line
    readonly property int section: 28       // over a heading; 12 under it
    // Corners. What a finger presses is round all the way: half its height, not one of these.
    readonly property var corner: ({
        key: 12,            // a key
        inner: 20,          // a picture or a bubble inside another shape, a row while it is pressed
        note: 28,           // a notification, a result, a menu
        group: 30,          // rows that belong together, a card on a page
        card: 34,           // the block, a photo, the player, an app in the switcher, what rings
        screen: 46,         // a whole page: the glass's own
        // Names of before, until the last page that has them is done.
        chip: 12, row: 20, bubble: 20, control: 26, answer: 30, hit: 28, ring: 34, cover: 34, tile: 35
    })
    // Text, and the weight each has: 600 for a caption and from heading up, 500 for
    // a label and a row, 400 for small. From heading up, letters stand 0.02 closer.
    readonly property var text: ({
        caption: 12,        // in or on something small
        label: 13,          // under an icon, a tile's state
        small: 15,          // a second line, a value, a time, a small button
        row: 17,            // a row, a field, a button, a person's name
        heading: 20,        // over a group, home's date
        card: 24,           // the title in a block or on a photo
        page: 32,           // a page's title; a PIN key's digit, at 400
        figure: 42,
        least: 12, mark: 12, tag: 12, count: 12, state: 13, detail: 15, plain: 15, name: 17, entry: 17, strong: 17, button: 17,
        lead: 20, folder: 20, title: 20, head: 24, cover: 24, big: 32, digit: 32
    })

    // Names of before, until the last page that has them is done.
    readonly property int margin: root.inset
    readonly property string titleFont: root.font
    readonly property color accent: root.ink
    readonly property color appAccent: root.ink
    readonly property color appAccentInk: root.litInk
    readonly property color pageWaiting: root.second
    readonly property color unread: root.block
}
