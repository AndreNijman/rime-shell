import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Widgets
import "../../../"
import "../../"
import "../../../components"
import "../../../components/config"
import "../../../components/controls"

// Appearance in the new look (SettingsLook), under the page's own Top bar
// section. The settings, the services and the page are AppearancePage's; the
// night light is on Displays here.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0

    // A picture asked for by path: whether it can be read is only known once
    // it has been tried.
    component Probe: Image {
        visible: false
        asynchronous: true
        sourceSize: Qt.size(64, 64)
    }
    function _name(path) { return String(path).split("/").pop() }
    function _bare(path) { 
        const n = root._name(path).replace(/\.[^.]+$/, "")
        return n.charAt(0).toUpperCase() + n.slice(1)
    }

    CfgSection {
        id: walls
        title: "Wallpaper"
        readonly property var list: WallpaperService.wallpapers
        property bool all: false
        readonly property int most: 12
        // The first three rows, and the one in use wherever it is.
        readonly property var shownList: {
            if (walls.all || walls.list.length <= walls.most) return walls.list
            const first = walls.list.slice(0, walls.most)
            const now = WallpaperService.currentWall
            if (first.indexOf(now) < 0 && walls.list.indexOf(now) >= 0) first[walls.most - 1] = now
            return first
        }

        CfgRow {
            label: walls.list.length === 0 ? "No wallpapers yet"
                 : WallpaperService.currentWall !== "" ? root._bare(WallpaperService.currentWall) : "No wallpaper chosen"
            description: WallpaperService.applying ? "Changing the wallpaper and the colours…"
                : looking.running ? "Looking in " + WallpaperService.wallpaperDir + "…"
                : walls.list.length === 0 ? "Add pictures to " + WallpaperService.wallpaperDir + ", then look again."
                : WallpaperService.currentWall.replace(Quickshell.env("HOME") || "\u0000", "~")
            plainText: true
            CfgButton {
                art:      "up"
                label:    looking.running ? "Looking…" : "Look again"
                turning:  looking.running
                enabled:  !looking.running
                onClicked: { WallpaperService.refresh(); looking.restart() }
                Timer { id: looking; interval: 700 }
            }
        }

        FocusScope {
            id: grid
            visible: walls.list.length > 0
            width: parent.width
            height: pictures.height + theme.px(32)
            readonly property int cols: width < theme.px(560) ? 3 : 4
            readonly property real gap: theme.px(12)
            readonly property real cellW: (width - (cols - 1) * gap) / cols
            readonly property real cellH: Math.round(cellW * 9.4 / 16)

            property int at: 0
            function go(i) {
                grid.at = Math.max(0, Math.min(walls.shownList.length - 1, i))
                const it = rep.itemAt(grid.at)
                if (it) it.forceActiveFocus()
            }

            Accessible.role: Accessible.Grouping
            Accessible.name: "Wallpapers"

            Grid {
                id: pictures
                y: theme.px(16)
                columns: grid.cols
                spacing: grid.gap
                Repeater {
                    id: rep
                    model: walls.shownList
                    delegate: RimePressable {
                        id: wall
                        required property string modelData
                        required property int index
                        readonly property bool chosen: WallpaperService.currentWall === wall.modelData
                        width: grid.cellW; height: grid.cellH
                        radius: theme.px(11)
                        activeFocusOnTab: wall.index === Math.max(0, walls.shownList.indexOf(WallpaperService.currentWall))
                        Accessible.role: Accessible.RadioButton
                        Accessible.checkable: true
                        Accessible.checked: wall.chosen
                        Accessible.name: root._bare(wall.modelData)
                        onActiveFocusChanged: if (activeFocus) grid.at = wall.index
                        onActivated: if (!WallpaperService.applying) WallpaperService.apply(wall.modelData)
                        readonly property int ahead: Qt.application.layoutDirection === Qt.RightToLeft ? -1 : 1
                        Keys.onLeftPressed:  grid.go(wall.index - wall.ahead)
                        Keys.onRightPressed: grid.go(wall.index + wall.ahead)
                        Keys.onUpPressed:    grid.go(wall.index - grid.cols)
                        Keys.onDownPressed:  grid.go(wall.index + grid.cols)

                        ClippingRectangle {
                            id: pic
                            anchors.fill: parent
                            radius: wall.radius
                            color: SettingsLook.chip
                            Image {
                                anchors.fill: parent
                                source: "file://" + wall.modelData
                                sourceSize.width: Math.ceil(grid.cellW * Screen.devicePixelRatio)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                opacity: status === Image.Ready ? 1 : 0
                                Behavior on opacity { MotionFade {} }
                            }
                            Rectangle {
                                x: theme.px(9)
                                y: parent.height - height - theme.px(7)
                                width: Math.min(parent.width - 2 * x, says.implicitWidth + theme.px(14))
                                height: theme.px(20)
                                radius: theme.px(7)
                                color: Qt.rgba(0, 0, 0, 0.72)
                                Text {
                                    id: says
                                    anchors { fill: parent; leftMargin: theme.px(7); rightMargin: theme.px(7) }
                                    verticalAlignment: Text.AlignVCenter
                                    text: root._bare(wall.modelData)
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: Theme.fontUi
                                    font.pixelSize: theme.fs(12)
                                    font.weight: Font.DemiBold
                                    color: Theme.fixedLight
                                }
                            }
                        }
                        LookRing { target: pic; on: wall.chosen }
                        RimeFocusRing { target: wall }
                    }
                }
            }
        }
        CfgRow {
            visible: walls.list.length > walls.most
            label: walls.all ? "All " + walls.list.length + " wallpapers" : walls.most + " of " + walls.list.length + " wallpapers"
            CfgButton { label: walls.all ? "Show fewer" : "Show all"; onClicked: walls.all = !walls.all }
        }
    }

    CfgSection {
        title: "Colours"
        CfgRow {
            label: "Light or dark"
            description: "Which half of the wallpaper's colours the Shell uses."
            CfgSegmented {
                options: WallpaperService.modes.map(m => ({ value: m, label: m === "dark" ? "Dark" : "Light" }))
                value: WallpaperService.mode
                onSelected: function (v) { WallpaperService.setMode(v) }
            }
        }
        CfgRow {
            label: "Colour scheme"
            description: "How the Shell picks its colours from the wallpaper."
            wide: true
            CfgSegmented {
                options: WallpaperService.schemes.map(function (s) {
                    const t = s.replace(/-/g, " ")
                    return { value: s, label: t.charAt(0).toUpperCase() + t.slice(1) }
                })
                value: WallpaperService.scheme
                onSelected: function (v) {
                    WallpaperService.scheme = v
                    if (WallpaperService.currentWall !== "") WallpaperService.apply(WallpaperService.currentWall)
                }
            }
        }
        CfgRow {
            id: paletteRow
            label: "Palette"
            description: Theme.hasCustomPalette ? "Custom colours active. Click any swatch to edit." : "Click any swatch to pick a custom colour."
            resettable: Theme.hasCustomPalette
            onResetClicked: { Theme.clearCustomPalette(); paletteRow.editing = "" }
            wide: true
            property string editing: ""
            readonly property var swatches: [
                { k: "background", c: Theme.background, n: "Background", edit: true },
                { k: "active",     c: Theme.active,     n: "Accent",     edit: true },
                { k: "text",       c: Theme.text,       n: "Text",       edit: true },
                { k: "subtext",    c: Theme.subtext,    n: "Dim text",   edit: true },
                { k: "icon",       c: Theme.icon,       n: "Icons",      edit: true },
                { k: "border",     c: Theme.border,     n: "Borders",    edit: true },
                { k: "onAccent",   c: Theme.onAccent,   n: "On accent",  edit: false }
            ]
            function toHex(col) {
                const h = v => Math.max(0, Math.min(255, Math.round(v * 255))).toString(16).padStart(2, "0")
                return "#" + h(col.r) + h(col.g) + h(col.b)
            }
            readonly property var activeSwatch: swatches.find(s => s.k === editing) || null
            Column {
                id: paletteCol
                width: parent.width
                spacing: theme.px(12)
                readonly property real naturalWidth: theme.px(700)
                Row {
                    id: strip
                    width: parent.width
                    spacing: theme.px(10)
                    Repeater {
                        model: paletteRow.swatches
                        delegate: Item {
                            required property var modelData
                            width: (strip.width - 6 * strip.spacing) / 7
                            height: sw.implicitHeight
                            CfgSwatch {
                                id: sw
                                width: parent.width
                                swatchColor: modelData.c
                                label: modelData.n
                            }
                            Rectangle {
                                visible: modelData.edit && (paletteRow.editing === modelData.k || swArea.containsMouse)
                                width: parent.width; height: theme.px(36); radius: theme.px(9)
                                color: "transparent"
                                border.width: 2
                                border.color: paletteRow.editing === modelData.k ? Theme.active : Theme.textSecondary
                            }
                            Rectangle {
                                visible: modelData.edit && Theme.customPalette && Theme.customPalette[modelData.k] !== undefined
                                width: theme.px(6); height: width; radius: width / 2
                                anchors.right: parent.right; anchors.top: parent.top
                                anchors.margins: theme.px(4)
                                color: Theme.active
                            }
                            MouseArea {
                                id: swArea
                                anchors.fill: parent
                                enabled: modelData.edit
                                hoverEnabled: modelData.edit
                                cursorShape: modelData.edit ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: paletteRow.editing = paletteRow.editing === modelData.k ? "" : modelData.k
                            }
                        }
                    }
                }
                Rectangle {
                    visible: paletteRow.activeSwatch !== null
                    width: parent.width
                    height: editorCol.implicitHeight + theme.px(20)
                    radius: theme.px(11)
                    color: Theme.surfaceRaised
                    border.width: 1; border.color: Theme.outlineSoft
                    Column {
                        id: editorCol
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: theme.px(12)
                        spacing: theme.px(8)
                        readonly property color cur: paletteRow.activeSwatch ? paletteRow.activeSwatch.c : Theme.active
                        Row {
                            width: parent.width
                            spacing: theme.px(10)
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: theme.px(26); height: width; radius: theme.px(7)
                                color: editorCol.cur
                                border.width: 1; border.color: Theme.outlineSoft
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: paletteRow.activeSwatch ? paletteRow.activeSwatch.n : ""
                                color: Theme.textPrimary
                                font.pixelSize: theme.fs(13)
                                font.weight: Font.DemiBold
                            }
                            CfgTextField {
                                width: theme.px(120)
                                placeholder: "#rrggbb"
                                text: paletteRow.activeSwatch ? paletteRow.toHex(editorCol.cur) : ""
                                onAccepted: function (t) {
                                    const s = t.trim()
                                    const hx = s.startsWith("#") ? s : ("#" + s)
                                    if (paletteRow.activeSwatch && /^#[0-9a-fA-F]{6}$/.test(hx))
                                        Theme.setCustomColor(paletteRow.activeSwatch.k, hx)
                                }
                            }
                            CfgButton {
                                visible: paletteRow.activeSwatch !== null && Theme.customPalette && Theme.customPalette[paletteRow.activeSwatch.k] !== undefined
                                label: "Reset colour"
                                onClicked: if (paletteRow.activeSwatch) Theme.resetCustomColor(paletteRow.activeSwatch.k)
                            }
                        }
                        Row {
                            width: parent.width
                            spacing: theme.px(10)
                            Repeater {
                                model: [
                                    { ch: "r", label: "R" },
                                    { ch: "g", label: "G" },
                                    { ch: "b", label: "B" }
                                ]
                                delegate: Row {
                                    required property var modelData
                                    width: (parent.width - 2 * parent.spacing) / 3
                                    spacing: theme.px(6)
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label
                                        color: Theme.textSecondary
                                        font.pixelSize: theme.fs(11)
                                        font.weight: Font.Bold
                                    }
                                    CfgSlider {
                                        width: parent.width - theme.px(16)
                                        from: 0; to: 255; step: 1; suffix: ""
                                        value: Math.round(editorCol.cur[modelData.ch] * 255)
                                        onMoved: function (v) {
                                            if (!paletteRow.activeSwatch) return
                                            const r = modelData.ch === "r" ? v / 255 : editorCol.cur.r
                                            const g = modelData.ch === "g" ? v / 255 : editorCol.cur.g
                                            const b = modelData.ch === "b" ? v / 255 : editorCol.cur.b
                                            const h = x => Math.max(0, Math.min(255, Math.round(x * 255))).toString(16).padStart(2, "0")
                                            Theme.setCustomColor(paletteRow.activeSwatch.k, "#" + h(r) + h(g) + h(b))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    CfgSection {
        title: "Login and lock screens"
        CfgRow {
            label: "Style"
            description: SettingsService.lockStyle === "drift"
                ? "The date hangs from the top edge, and the password field sits in a dock at the bottom."
                : "The clock and the password field in the middle of the screen."
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("lockStyle")
            onResetClicked: SettingsService.reset("lockStyle")
            CfgSegmented {
                options: [
                    { value: "drift",   label: "Drift" },
                    { value: "classic", label: "Classic (legacy)" }
                ]
                value: SettingsService.lockStyle
                onSelected: function (v) { SettingsService.set("lockStyle", v) }
            }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("lockBackground")
            onResetClicked: SettingsService.reset("lockBackground")
            label: "Background"
            plainText: true
            description: SettingsService.lockBackground === "" ? "Same as the wallpaper"
                : lockProbe.status === Image.Error ? "That picture cannot be read, so the lock screen has a plain background."
                : root._name(SettingsService.lockBackground)
            Row {
                spacing: theme.px(8)
                CfgButton {
                    visible: SettingsService.lockBackground !== ""
                    label: "Use default"
                    onClicked: SettingsService.set("lockBackground", "")
                }
                CfgTextField {
                    text: SettingsService.lockBackground
                    placeholder: "Path to a picture"
                    invalid: SettingsService.lockBackground !== "" && lockProbe.status === Image.Error
                    onAccepted: function (t) { SettingsService.set("lockBackground", t.trim()) }
                    onEdited:   function (t) { SettingsService.set("lockBackground", t.trim()) }
                }
                CfgPickPath {
                    start: SettingsService.lockBackground
                    onPicked: function (p) { SettingsService.set("lockBackground", p) }
                }
            }
            Probe {
                id: lockProbe
                parent: root
                source: SettingsService.lockBackground.startsWith("/") ? "file://" + SettingsService.lockBackground : SettingsService.lockBackground
            }
        }
    }

    CfgSection {
        title: "Profile picture"
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("avatarPath")
            onResetClicked: SettingsService.reset("avatarPath")
            label: "Picture"
            plainText: true
            description: SettingsService.avatarPath === "" ? "Same as the wallpaper"
                : avatarProbe.status === Image.Error ? "That picture cannot be read. The dashboard shows the default instead."
                : root._name(SettingsService.avatarFile)
            lead: Component {
                ClippingRectangle {
                    radius: width / 2
                    color: SettingsLook.chip
                    Image {
                        anchors.fill: parent
                        readonly property string from: SettingsService.avatarFile || WallpaperService.currentWall
                        source: from !== "" ? "file://" + from : ""
                        sourceSize: Qt.size(96, 96)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
            }
            Row {
                spacing: theme.px(8)
                CfgButton {
                    visible: SettingsService.avatarPath !== ""
                    label: "Use default"
                    onClicked: SettingsService.set("avatarPath", "")
                }
                CfgTextField {
                    text: SettingsService.avatarPath
                    placeholder: "Path to a picture"
                    invalid: SettingsService.avatarPath !== "" && avatarProbe.status === Image.Error
                    onAccepted: function (t) { SettingsService.set("avatarPath", t.trim()) }
                    onEdited:   function (t) { SettingsService.set("avatarPath", t.trim()) }
                }
                CfgPickPath {
                    start: SettingsService.avatarFile
                    onPicked: function (p) { SettingsService.set("avatarPath", p) }
                }
            }
            Probe {
                id: avatarProbe
                parent: root
                source: SettingsService.avatarFile !== "" ? "file://" + SettingsService.avatarFile : ""
            }
        }
    }

    CfgSection {
        title: "Shape"

        // The top of a screen with the classic bar at its real size, redrawn
        // while the sliders move.
        Item {
            width: parent.width
            height: theme.px(132 + 32)
            LookPicture {
                id: shot
                y: theme.px(16)
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillColor: SettingsLook.chip
                        PathSvg {
                            path: {
                                const w = shot.width, b = theme.px(SettingsService.borderWidth), r = theme.px(SettingsService.cornerRadius)
                                const H = theme.px(SettingsService.notchHeight), n = Math.min(theme.px(SettingsService.notchRadius), H / 2)
                                const l = w / 2 - theme.px(120), q = w / 2 + theme.px(120), foot = Math.max(H, b + n), side = Math.max(b + n, H - n)
                                const end = shot.height + theme.px(60)
                                // One outline, round the outside and back along the inner edge.
                                return "M0 " + end + "V0H" + w + "V" + end + "H" + (w - b) + "V" + (b + r)
                                    + "Q" + (w - b) + " " + b + " " + (w - b - r) + " " + b
                                    + "H" + (q + n) + "Q" + q + " " + b + " " + q + " " + (b + n)
                                    + "V" + side + "Q" + q + " " + foot + " " + (q - n) + " " + foot
                                    + "H" + (l + n) + "Q" + l + " " + foot + " " + l + " " + side
                                    + "V" + (b + n) + "Q" + l + " " + b + " " + (l - n) + " " + b
                                    + "H" + (b + r) + "Q" + b + " " + b + " " + b + " " + (b + r) + "V" + end + "Z"
                            }
                        }
                    }
                }
            }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("cornerRadius")
            onResetClicked: SettingsService.reset("cornerRadius")
            label: "Corner radius"
            description: "How round panels and cards are."
            CfgSlider { from: 0; to: 40; suffix: " px"; value: SettingsService.cornerRadius
                onMoved: function (v) { SettingsService.set("cornerRadius", v) } }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("borderWidth")
            onResetClicked: SettingsService.reset("borderWidth")
            label: "Frame thickness"
            description: "The frame around the screen. Classic bar only."
            CfgSlider { from: 0; to: 24; suffix: " px"; value: SettingsService.borderWidth
                onMoved: function (v) { SettingsService.set("borderWidth", v) } }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("notchRadius")
            onResetClicked: SettingsService.reset("notchRadius")
            label: "Notch radius"
            description: "Classic bar only."
            CfgSlider { from: 0; to: 30; suffix: " px"; value: SettingsService.notchRadius
                onMoved: function (v) { SettingsService.set("notchRadius", v) } }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("notchHeight")
            onResetClicked: SettingsService.reset("notchHeight")
            label: "Notch height"
            description: "Classic bar only."
            CfgSlider { from: 24; to: 72; suffix: " px"; value: SettingsService.notchHeight
                onMoved: function (v) { SettingsService.set("notchHeight", v) } }
        }
        CfgRow {
            label: "Reset the shape"
            description: "Corners, frame and notch go back to how Rime ships them."
            CfgButton {
                art: "undo"
                label: "Reset"
                enabled: SettingsService.cornerRadius !== 17 || SettingsService.borderWidth !== 6
                      || SettingsService.notchRadius !== 15 || SettingsService.notchHeight !== 40
                onClicked: {
                    SettingsService.set("cornerRadius", 17)
                    SettingsService.set("borderWidth", 6)
                    SettingsService.set("notchRadius", 15)
                    SettingsService.set("notchHeight", 40)
                }
            }
        }
    }
}
