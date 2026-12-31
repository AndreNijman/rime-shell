import Quickshell
import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "../../"
import "../../components"
import "../../components/controls"
import "../"
import "../../nexus"

// Right column — brightness slider + scrollable quick-settings grid.

StatCard {
    id: root
    padding: 0
    focus: true

    // Set by DashHome: "these tiles are genuinely in front of a user". Gates the
    // nmcli/bluetoothctl/rfkill poll below.
    property bool onScreen: false

    // What the tiles say and do: shared with the new top bar's quick settings.
    QuickToggles { id: quick; onScreen: root.onScreen }

    // ── Eight tiles, and More ────────────────────────────────────────────────
    // Wi-Fi, Bluetooth, Airplane Mode, Night Light, Caffeine, Focus Mode, Do Not
    // Disturb and Screen Recording. Hotspot, Filter, the lid, the notepad and
    // the plugins' tiles are in a second grid behind a More row that opens in
    // place.
    property bool moreOpen: false

    // Where a tile's own settings are, for its chevron, a right-click or a
    // long press. The Dashboard closes on the way.
    function openTileHome(target) {
        const at = target.indexOf(":")
        const kind = target.slice(0, at), arg = target.slice(at + 1)
        const screen = Popups.dashboardScreen
        Popups.closeAll()
        if (kind === "network") {
            Popups.networkPage = arg
            Popups.networkOpen = true
        } else if (kind === "nexus") {
            NexusState.openAt(arg, screen)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  UI
    // ─────────────────────────────────────────────────────────────────────────
    Column {
        anchors { fill: parent; margins: 12 }
        spacing: 0

        // ── Brightness ────────────────────────────────────────────────────────
        Item {
            width: parent.width
            height: 52

            SectionLabel {
                id: brightLbl
                anchors { left: parent.left; top: parent.top }
                text: "Brightness"
            }
            Text {
                anchors { right: parent.right; top: parent.top }
                text: Math.round(quick._brightVal * 100) + "%"
                // A value: the readout treatment (UI/UX Phase 17).
                font.pixelSize: theme.typeMono; font.family: Theme.fontMono
                color: Theme.textSecondary
            }

            Row {
                anchors { left: parent.left; right: parent.right; top: brightLbl.bottom; topMargin: 8 }
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰃞"; font.pixelSize: theme.fs(13)
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)
                }

                Item {
                    id: btw
                    width: parent.width - 13 - 13 - parent.spacing * 2
                    height: 30; anchors.verticalCenter: parent.verticalCenter
                    anchors.bottomMargin: 30
                    readonly property int thumbD: 14

                    // On the keyboard, as the audio sliders (ChannelColumn): a
                    // Tab stop; Up/Right and Down/Left step 5 %, Page Up/Down
                    // 20 %, Home and End the ends (the service floors a zero).
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Slider
                    Accessible.name: "Brightness"
                    Accessible.description: Math.round(quick._brightVal * 100) + "%"
                    function _nudge(d) { quick._setBright(Math.max(0, Math.min(1, quick._brightVal + d))) }
                    Keys.onPressed: function (event) {
                        if      (event.key === Qt.Key_Up   || event.key === Qt.Key_Right) btw._nudge(0.05)
                        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Left)  btw._nudge(-0.05)
                        else if (event.key === Qt.Key_PageUp)   btw._nudge(0.2)
                        else if (event.key === Qt.Key_PageDown) btw._nudge(-0.2)
                        else if (event.key === Qt.Key_Home)     quick._setBright(0)
                        else if (event.key === Qt.Key_End)      quick._setBright(1)
                        else return
                        event.accepted = true
                    }
                    Rectangle {
                        anchors.fill: btrack; anchors.margins: -5
                        radius: height / 2
                        color: "transparent"; border.width: 2; border.color: Theme.accentText
                        visible: btw.activeFocus
                    }

                    Rectangle {
                        id: btrack
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width; height: 5; radius: height / 2
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                        Rectangle {
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                            width: bfillW.value
                            // Glides only for a change made elsewhere (a brightness
                            // key) while the Dashboard is on screen; hidden or under
                            // the pointer it snaps, so it neither opens on an old
                            // level nor trails the finger (the "jitter";
                            // ChannelColumn, the same).
                            SpringFollower { id: bfillW; role: "valueFollow"
                                             live: !bdrag.pressed
                                                   && btrack.visible && (btrack.Window.window ? btrack.Window.window.visible : false)
                                             target: Math.max(btrack.radius * 2, btrack.width * quick._brightVal) }
                            radius: parent.radius; color: Theme.active
                        }
                        // Drag or click to set brightness. No wheel handler: a
                        // value bar in this shell never reads the wheel.
                        MouseArea {
                            id: bdrag
                            // A 5 px bar with a 32 px target (hitMin): its row
                            // holds nothing else to press; x still maps 1:1.
                            anchors.fill: parent; anchors.topMargin: -13.5; anchors.bottomMargin: -13.5
                            cursorShape: Qt.PointingHandCursor
                            function _c(mx) {
                                return Math.max(0.0, Math.min(1.0,
                                    (mx - btw.thumbD/2) / (btrack.width - btw.thumbD)))
                            }
                            onPressed:         quick._setBright(_c(mouseX))
                            onPositionChanged: if (pressed) quick._setBright(_c(mouseX))
                        }
                    }

                    Rectangle {
                        width: btw.thumbD; height: btw.thumbD; radius: btw.thumbD / 2
                        color: Theme.fixedLight; anchors.verticalCenter: parent.verticalCenter
                        x: bthumbX.value
                        SpringFollower { id: bthumbX; role: "valueFollow"
                                         live: !bdrag.pressed
                                               && btrack.visible && (btrack.Window.window ? btrack.Window.window.visible : false)
                                         target: Math.max(0, Math.min(btw.width - btw.thumbD, quick._brightVal * (btw.width - btw.thumbD))) }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰃠"; font.pixelSize: theme.fs(13)
                    color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.75)
                }
            }
        }

        Rectangle {
            width: parent.width; height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
        }
        Item { width: parent.width; height: 8 }

        SectionLabel {
            id: qsLbl; width: parent.width
            text: "Quick settings"
        }
        Item { width: parent.width; height: 8 }

        // ── Tile grid ─────────────────────────────────────────────────────────
        Item {
            id: gridBox
            width:  parent.width
            height: root.height - 12 - 52 - 1 - 8 - qsLbl.height - 8

            // Whole rows only. The grid scrolls when there are more tiles than
            // room, and the window onto it used to stop wherever the card did,
            // so at 1920x1080 the last row it showed was cut through its
            // labels. The window is now a whole number of rows tall, at rest
            // at either end of the scroll; the bar at its right edge says
            // there is more.
            readonly property real rowStep: tileGrid.btnH + tileGrid.spacing
            readonly property int  rowsTotal: {
                let n = 0
                for (const c of tileGrid.visibleChildren)
                    if (c.width > 0 && c.height > 0) n++      // a Repeater is a child too
                return Math.ceil(n / tileGrid.columns)
            }
            readonly property int  rowsFit: Math.max(1, Math.floor((gridBox.height + tileGrid.spacing) / gridBox.rowStep))
            readonly property bool scrolls: gridBox.rowsTotal > gridBox.rowsFit

            Flickable {
                id: flick
                // 4 px past the column on every side, and the grid inset by the
                // same 4: the tiles sit where they did, and the clip leaves room
                // for a focus ring (RimeFocusRing draws 4 px outside its tile).
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: -4 }
                height: gridBox.scrolls ? gridBox.rowsFit * gridBox.rowStep - tileGrid.spacing + 8
                                        : gridBox.height + 8
                contentWidth:   width
                contentHeight:  tileGrid.implicitHeight + 8
                                + (moreLoader.item ? tileGrid.spacing + moreLoader.item.implicitHeight : 0)
                clip:           true
                boundsBehavior: Flickable.StopAtBounds

                // Tab onto a tile below the fold scrolls it into view.
                function keepInView(item) {
                    const y = item.mapToItem(flick.contentItem, 0, 0).y
                    if (y - 4 < flick.contentY)
                        flick.contentY = Math.max(0, y - 4)
                    else if (y + item.height + 4 > flick.contentY + flick.height)
                        flick.contentY = Math.min(flick.contentHeight - flick.height,
                                                  y + item.height + 4 - flick.height)
                }

                // The four tiles the More grid holds.
                component HotspotTile: TglBtn {
                    homeTarget: "network:hotspot"
                    on: quick.hotspotOn || quick.hotspotBusy
                    icon: "󰀃"
                    label: "Hotspot"
                    sublabel: quick.hotspotLabel
                    onToggled: quick._hotspotToggle()
                }
                component FilterTile: TglBtn {
                    on:       quick.currentFilter !== ""
                    icon:     "󱡓"
                    label:    "Filter"
                    sublabel: quick.currentFilter !== "" ? quick.currentFilter : ""
                    onToggled: quick._filterOpen()
                }
                component LidTile: TglBtn {
                    homeTarget: "nexus:lid"
                    on:       quick.lidTile.on
                    icon:     quick.lidTile.icon
                    label:    quick.lidTile.label
                    sublabel: quick.lidTile.sublabel
                    onToggled: quick._lidToggle()
                }
                component NotepadTile: TglBtn {
                    on:    NotepadState.open
                    icon:  "󰎞"
                    label: "Notepad"
                    onToggled: {
                        if (NotepadState.open) { NotepadState.close(); return }
                        const screen = Popups.dashboardScreen !== "" ? Popups.dashboardScreen : IpcManager.focusedScreenName()
                        Popups.closeAll()
                        NotepadState.openAt(screen)
                    }
                }

                component TglBtn: RimePressable {
                    id: btn
                    required property bool   on
                    required property string icon
                    required property string label
                    property  string sublabel: ""
                    // Where this tile's own settings are ("network:<tab>" or
                    // "nexus:<page>"): a chevron, a
                    // right-click and a long press go there.
                    property  string homeTarget: ""
                    property  bool   _held: false
                    signal toggled()

                    // The tile (UI/UX Phase 17): one surface and one label say
                    // on or off. It said it four ways — the fill, a status dot,
                    // the icon's colour and the label's weight — and drew a
                    // border round each of ten tiles inside a bordered card. Off
                    // is the card's second surface level, on is the accent
                    // container; the sublabel line is always reserved, so every
                    // label in a row sits on one baseline.
                    radius: theme.radiusM
                    Accessible.checkable: true
                    Accessible.checked: btn.on
                    Accessible.name: btn.label + (btn.sublabel !== "" ? ", " + btn.sublabel : "")
                    // A long press went to the tile's settings: its release
                    // is not also a toggle.
                    onActivated: { if (btn._held) { btn._held = false; return } btn.toggled() }
                    onActiveFocusChanged: if (btn.activeFocus) flick.keepInView(btn)

                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: btn.tint(btn.on ? Theme.accentContainer : Theme.surfaceOverlay)
                        Behavior on color { MotionColor { role: "state" } }
                    }

                    Text {
                        anchors { top: parent.top; left: parent.left; margins: theme.px(9) }
                        text: btn.icon; font.pixelSize: theme.fs(17)
                        color: btn.on ? Theme.textOnAccentContainer : Theme.iconDefault
                        Behavior on color { MotionColor { role: "state" } }
                    }
                    Column {
                        id: tileText
                        // A two-line sublabel sits the block 2 px lower and
                        // drops the gap, so the label stays clear of the icon.
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                                  margins: theme.px(8); bottomMargin: subText.long ? theme.px(6) : theme.px(8) }
                        spacing: subText.long ? 0 : theme.px(1)
                        // The caption size, shrinking to fit a narrow tile rather than
                        // eliding "Do Not Disturb" to "Do Not Dist…" — never under 9.
                        Text {
                            width: parent.width
                            text: btn.label
                            font.pixelSize: theme.typeCaption; font.weight: Font.Medium
                            fontSizeMode: Text.HorizontalFit; minimumPixelSize: theme.fs(9)
                            color: btn.on ? Theme.textOnAccentContainer : Theme.textSecondary
                            elide: Text.ElideRight
                            Behavior on color { MotionColor { role: "state" } }
                        }
                        // One line in the mono caption while it fits. A longer
                        // one ("lid behaviour unknown", "docked — logind
                        // ignores the lid") takes two lines in the narrower UI
                        // face instead of losing its end; the column grows
                        // upward into the room under the icon.
                        Item {
                            width: parent.width
                            height: Math.max(theme.px(13), subText.implicitHeight)
                            TextMetrics {
                                id: subOneLine
                                font.pixelSize: theme.typeCaption; font.family: Theme.fontMono
                                text: btn.sublabel
                            }
                            Text {
                                id: subText
                                readonly property bool long: subOneLine.advanceWidth > parent.width
                                width: parent.width
                                text: btn.sublabel
                                font.pixelSize: long ? theme.fs(9) : theme.typeCaption
                                font.family: long ? Theme.fontUi : Theme.fontMono
                                lineHeight: long ? 0.85 : 1
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                color: btn.on ? Theme.textOnAccentContainer : Theme.textTertiary
                                opacity: btn.on ? 0.8 : 1
                                elide: Text.ElideRight
                            }
                        }
                    }
                    RimeFocusRing { target: btn }

                    Loader {
                        anchors.fill: parent
                        active: btn.homeTarget !== ""
                        sourceComponent: Item {
                            // A press starts clean: a long press whose release
                            // never arrived (the Dashboard closed under it)
                            // must not eat the next click.
                            Connections {
                                target: btn
                                function onPressedChanged() { if (btn.pressed) btn._held = false }
                            }
                            TapHandler {
                                acceptedButtons: Qt.RightButton
                                onTapped: root.openTileHome(btn.homeTarget)
                            }
                            // The long press is timed off the tile's own press.
                            // A left-button TapHandler here sits above the tile's
                            // MouseArea and takes the press from it, so a click on
                            // the tile did nothing at all.
                            Timer {
                                objectName: "tileHold"
                                interval: Application.styleHints.mousePressAndHoldInterval
                                running: btn.pressed
                                onTriggered: { btn._held = true; root.openTileHome(btn.homeTarget) }
                            }
                            RimePressable {
                                id: chevron
                                objectName: "tileChevron"
                                // A full hitMin target in the tile's corner;
                                // the circle drawn in it is smaller.
                                anchors { top: parent.top; right: parent.right }
                                width: theme.hitMin; height: theme.hitMin
                                radius: width / 2
                                Accessible.name: btn.label + " settings"
                                onActivated: root.openTileHome(btn.homeTarget)
                                onActiveFocusChanged: if (chevron.activeFocus) flick.keepInView(btn)
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: theme.px(22); height: width; radius: width / 2
                                    color: chevron.stateLayer()
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰅂"
                                    font.pixelSize: theme.fs(13)
                                    color: btn.on ? Theme.textOnAccentContainer : Theme.iconDefault
                                }
                                RimeFocusRing { target: chevron }
                            }
                        }
                    }
                }

                Grid {
                    id: tileGrid
                    objectName: "quickTileGrid"
                    anchors.left: parent.left; anchors.leftMargin: 4; y: 4   // an anchor, so a mirrored row insets the same
                    width: flick.width - 8
                    columns: 2; spacing: 6

                    readonly property real btnW: (width - spacing) / 2
                    // The token's height (72), not 85 % of the width (76): five
                    // rows of the latter ran through the card's clip mid-label.
                    readonly property real btnH: theme.tileHeight

                    TglBtn {
                        homeTarget: "network:wifi"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: quick.wifiOn && !quick.hotspotOn
                        icon: (quick.wifiOn && !quick.hotspotOn) ? "󰤨" : "󰤭"; label: "Wi-Fi"
                        sublabel: (quick.wifiOn && !quick.hotspotOn) && quick.wifiSSID !== "" ? quick.wifiSSID : (quick.hotspotOn ? "Used by Hotspot" : "")
                        onToggled: quick._wifiToggle()
                    }
                    TglBtn {
                        homeTarget: "network:bluetooth"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: quick.btOn; icon: quick.btOn ? "󰂱" : "󰂲"; label: "Bluetooth"
                        sublabel: quick.btOn && quick.btDevice !== "" ? quick.btDevice : ""
                        onToggled: quick._btToggle()
                    }
                    TglBtn {
                        homeTarget: "network:wifi"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: quick.airplaneOn; icon: "󰀝"; label: "Airplane Mode"
                        onToggled: quick._airplaneToggle()
                    }
                    TglBtn {
                        // NOT hidden on a capability any more. Every compositor
                        // this shell detects has a mechanism — hyprsunset on
                        // Hyprland, gammastep on labwc and niri — so the only
                        // way to reach `false` is a session the shell does not
                        // recognise, and on that one the tile says "Unsupported
                        // here" instead of disappearing. A control that vanishes
                        // is how a feature quietly stops existing on the
                        // compositor nobody tested; Caffeine next to it made the
                        // same argument first.
                        homeTarget: "nexus:appearance"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: quick.nightLightOn; icon: "󰖐"; label: "Night Light"
                        sublabel: quick.nightLightSub
                        onToggled: quick._nightLightToggle()
                    }
                    TglBtn {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: quick.caffeineOn; icon: "󰅶"; label: "Caffeine"
                        onToggled: quick._caffeineToggle()
                    }
                    TglBtn {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: ShellState.focusMode
                        icon: ShellState.focusMode ? "󱃕" : "󰍻"; label: "Focus Mode"
                        onToggled: FocusMode.toggle()
                    }
                    TglBtn {
                        homeTarget: "nexus:layout"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: ShellState.dnd; icon: ShellState.dnd ? "󰂛" : "󰂚"
                        label: "Do Not Disturb"
                        onToggled: quick._dndToggle()
                    }
                    TglBtn {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on:    ShellState.screenRecord || ScreenRecService.recording
                        icon:  ScreenRecService.recording ? "⏹" : "󰻂"
                        label: "Screen Recording"
                        sublabel: ScreenRecService.recording ? "Recording" : ""
                        onToggled: {
                            if (ScreenRecService.recording) {
                                ScreenRecService.stopRecording()
                            } else if (ShellState.screenRecord) {
                                ScreenRecService.cancelSetup()
                            } else {
                                Popups.closeAll()
                                ShellState.screenRecord = true
                            }
                        }
                    }
                }

                // ── More, and the grid it opens ───────────────────────────
                Loader {
                    id: moreLoader
                    anchors.left: parent.left; anchors.leftMargin: 4
                    y: tileGrid.y + tileGrid.height + tileGrid.spacing
                    width: tileGrid.width
                    sourceComponent: Column {
                        readonly property alias grid: moreGrid
                        spacing: tileGrid.spacing

                        RimePressable {
                            id: moreRow
                            objectName: "quickMoreRow"
                            width: parent.width
                            height: theme.px(32)
                            radius: theme.radiusM
                            // Hotspot, the lid and the notepad, Filter where
                            // there is a shader hook, and the plugins' tiles.
                            readonly property int count: (CompositorService.can.screenShader ? 4 : 3)
                                                         + quick.pluginTiles.tiles.length
                            Accessible.name: (root.moreOpen ? "Fewer" : "More") + " quick settings, " + moreRow.count
                            Accessible.checkable: true
                            Accessible.checked: root.moreOpen
                            onActivated: {
                                root.moreOpen = !root.moreOpen
                                if (root.moreOpen) Qt.callLater(() => flick.keepInView(moreGrid))
                            }
                            onActiveFocusChanged: if (moreRow.activeFocus) flick.keepInView(moreRow)
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: moreRow.tint(Theme.surfaceOverlay)
                            }
                            Text {
                                anchors { left: parent.left; leftMargin: theme.px(10); verticalCenter: parent.verticalCenter }
                                text: (root.moreOpen ? "Fewer" : "More") + "  ·  " + moreRow.count
                                font.pixelSize: theme.typeCaption; font.weight: Font.Medium
                                color: Theme.textSecondary
                            }
                            Text {
                                anchors { right: parent.right; rightMargin: theme.px(10); verticalCenter: parent.verticalCenter }
                                text: root.moreOpen ? "󰅃" : "󰅀"
                                font.pixelSize: theme.fs(14)
                                color: Theme.iconDefault
                            }
                            RimeFocusRing { target: moreRow }
                        }

                        Grid {
                            id: moreGrid
                            objectName: "quickMoreGrid"
                            visible: root.moreOpen
                            width: parent.width
                            columns: 2; spacing: tileGrid.spacing
                            HotspotTile { width: tileGrid.btnW; height: tileGrid.btnH }
                            // Opens the picker, does not toggle. Only Hyprland has
                            // the fullscreen-shader hook it needs.
                            FilterTile {
                                visible: CompositorService.can.screenShader
                                width: tileGrid.btnW; height: tileGrid.btnH
                            }
                            // Never hidden: a machine that reports no lid says so
                            // on the tile.
                            LidTile { width: tileGrid.btnW; height: tileGrid.btnH }
                            NotepadTile { width: tileGrid.btnW; height: tileGrid.btnH }
                            // Plugin tiles (roadmap §16) last, so the shell's own
                            // keep their places. The delegate is the shell's own
                            // tile: a plugin supplies four values, through
                            // Manifest.quickTile(), and paints nothing itself.
                            Repeater {
                                model: quick.pluginTiles.tiles
                                delegate: TglBtn {
                                    required property var modelData

                                    width: tileGrid.btnW; height: tileGrid.btnH
                                    on:       modelData.on
                                    icon:     modelData.icon
                                    label:    modelData.label
                                    sublabel: modelData.sublabel
                                    onToggled: quick.pluginTiles.toggle(modelData.pluginId)
                                }
                            }
                        }
                    }
                }
            }

            // Where the window is in the list, while there is more than it shows.
            Rectangle {
                objectName: "quickTileScrollBar"
                visible: gridBox.scrolls
                x: gridBox.width + theme.px(4)
                y: flick.y + 4 + flick.visibleArea.yPosition * (flick.height - 8)
                width: theme.px(3)
                height: flick.visibleArea.heightRatio * (flick.height - 8)
                radius: width / 2
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
            }
        }
    }

    // ── Filter picker popup ───────────────────────────────────────────────────
    // Floats above the bottom-right tile. z:20 renders it over the grid.
    // Anchored bottom-right of the StatCard's inner area.
    Rectangle {
        id: filterPicker
        visible:  quick.filterPickerOpen
        z:        20
        
        onVisibleChanged: {
            if (visible) {
                forceActiveFocus()
            } else {
                root.forceActiveFocus()
            }
        }

        Keys.onEscapePressed: function(event) {
            quick.filterPickerOpen = false
            event.accepted = true // <--- Prevents the dashboard from closing
        }

        anchors {
            right:        parent.right
            bottom:       parent.bottom
            rightMargin:  12
            bottomMargin: 12
        }

        width:  180
        // Height fits "Off" row + all shader rows, capped at 280
        height: Math.min(280, pickerCol.implicitHeight + 16)
        radius: theme.cornerRadius

        color: Qt.rgba(
            Math.min(1, Theme.background.r + 0.05),
            Math.min(1, Theme.background.g + 0.05),
            Math.min(1, Theme.background.b + 0.05),
            0.98)
        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10)
        border.width: 1

        // Subtle entrance scale + fade
        opacity: quick.filterPickerOpen ? 1 : 0
        scale:   quick.filterPickerOpen ? 1 : 0.95
        Behavior on opacity { MotionFade {} }
        Behavior on scale   { MotionMove { role: "surfaceEnterSmall"; curve: Motion.fastSpatial } }
        transformOrigin: Item.BottomRight

        // Dismiss when clicking outside the picker
        MouseArea {
            anchors.fill: parent
            // Swallow clicks so they don't fall through to tiles below
            onClicked: {} // intentionally empty — keeps picker open on internal clicks
        }

        Flickable {
            anchors { fill: parent; margins: 8 }
            contentWidth:   width
            contentHeight:  pickerCol.implicitHeight
            clip:           true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: pickerCol
                width: parent.width
                spacing: 2

                // Header label
                SectionLabel {
                    width: parent.width
                    text: "Shader"
                    leftPadding: 4
                    bottomPadding: 4
                }

                // "Off" row — always first
                RimePressable {
                    id: offBtn
                    width:  parent.width
                    height: 28
                    radius: 6; hitMargin: 2
                    property bool isActive: quick.currentFilter === ""
                    Accessible.checkable: true
                    Accessible.checked: offBtn.isActive
                    Accessible.name: "Filter off"
                    onActivated: quick._filterApply("")

                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: offBtn.isActive
                            ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.14)
                            : offBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) : "transparent"
                        Behavior on color { MotionColor { role: "state" } }
                    }

                    Row {
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        Text {
                            text:           offBtn.isActive ? "●" : "○"
                            font.pixelSize: theme.fs(9)
                            color: offBtn.isActive ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.30)
                            anchors.verticalCenter: parent.verticalCenter
                            Behavior on color { MotionColor { role: "state" } }
                        }
                        Text {
                            text:           "Off"
                            font.pixelSize: theme.fs(12)
                            color: offBtn.isActive ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.65)
                            anchors.verticalCenter: parent.verticalCenter
                            Behavior on color { MotionColor { role: "state" } }
                        }
                    }
                    RimeFocusRing { target: offBtn }
                }

                // Divider
                Rectangle {
                    width: parent.width; height: 1
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                }

                // Shader rows — populated by hyprshade ls
                Repeater {
                    model: quick.filterList
                    delegate: RimePressable {
                        id: shaderBtn
                        required property string modelData
                        property bool isActive: quick.currentFilter === modelData

                        width:  pickerCol.width
                        height: 28
                        radius: 6; hitMargin: 2
                        Accessible.checkable: true
                        Accessible.checked: shaderBtn.isActive
                        Accessible.name: "Filter: " + modelData
                        onActivated: quick._filterApply(modelData)

                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            color: shaderBtn.isActive
                                ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.14)
                                : shaderBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) : "transparent"
                            Behavior on color { MotionColor { role: "state" } }
                        }

                        Row {
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            spacing: 8
                            Text {
                                text:           shaderBtn.isActive ? "●" : "○"
                                font.pixelSize: theme.fs(9)
                                color: shaderBtn.isActive ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.30)
                                anchors.verticalCenter: parent.verticalCenter
                                Behavior on color { MotionColor { role: "state" } }
                            }
                            Text {
                                text:           modelData
                                font.pixelSize: theme.fs(12)
                                color: shaderBtn.isActive ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.65)
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                width: pickerCol.width - 38
                                Behavior on color { MotionColor { role: "state" } }
                            }
                        }
                        RimeFocusRing { target: shaderBtn }
                    }
                }

                // Empty state — shown while hyprshade ls is still running
                Text {
                    width:   parent.width
                    visible: quick.filterList.length === 0
                    text:    "Loading…"
                    font.pixelSize: theme.fs(11)
                    color:   Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.25)
                    horizontalAlignment: Text.AlignHCenter
                    topPadding: 4
                }
            }
        }
    }

    // Tap outside the picker to close it
    TapHandler {
        enabled: quick.filterPickerOpen
        onTapped: quick.filterPickerOpen = false
    }
}
