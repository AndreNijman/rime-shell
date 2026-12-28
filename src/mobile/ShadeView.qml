import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "../"
import "../components"
import "../services"
import "gestures.js" as Gestures

// Controls: the switches where a thumb is, and above them what has arrived. It
// grows out of the camera, or, held for at the bottom, out of the bottom edge.
// What is on it stays where it is and is uncovered; what it covers doesn't move.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    readonly property real open: MobileState.shade
    readonly property bool low: MobileState.shadeLow
    readonly property bool across: width > height
    visible: root.open > 0
    onVisibleChanged: if (!visible) { row.at = 0; side.target = 0; side.snap() } else Radios.readData()

    readonly property var battery: UPower.displayDevice
    readonly property string batteryLine: {
        const b = root.battery
        if (!b || !b.ready || !b.isLaptopBattery) return ""
        if (PhoneBattery.plugged && !PhoneBattery.charging) return PhoneBattery.percent + "%, plugged in but running down"
        const s = PhoneBattery.plugged ? b.timeToFull : b.timeToEmpty, m = Math.round(s / 60)
        // Hardly drawing anything, it promises days: that is not a forecast.
        const span = m <= 0 || m > 48 * 60 ? "" : ", about " + (m < 60 ? m + " min" : Math.round(m / 60) + " h") + (PhoneBattery.plugged ? " to full" : " left")
        return PhoneBattery.percent + "%" + (span === "" && PhoneBattery.plugged && !PhoneBattery.full ? ", plugged in" : span)
    }

    // While a reply is written the keyboard lies over the switches, and the cards
    // end above it.
    readonly property bool replying: MobileNotes.replyTo !== null
    readonly property real lifted: !root.replying || !OskService.open || root.across ? 0
                                   : Math.max(0, OskService.height + Phone.navHeight - (root.height - controls.y))
    function follow() {
        const i = MobileNotes.keys.findIndex(k => MobileNotes.group(k).notes.indexOf(MobileNotes.replyTo) >= 0)
        if (i >= 0) stack.positionViewAtIndex(i, ListView.Contain)
    }
    onReplyingChanged: if (replying) Qt.callLater(root.follow)
    onLiftedChanged: if (replying) Qt.callLater(root.follow)

    // What a held switch is called, in the line under the date.
    property string hint: ""
    Timer { id: hinted; interval: 2500; onTriggered: root.hint = "" }

    // Measured only while it is looked at.
    ServiceRef { service: PowerProfileService; active: root.open > 0 }

    MouseArea { anchors.fill: parent; onClicked: MobileState.setShade(false) }
    NotchShape {
        id: shape
        anchors.fill: parent
        low: root.low
        color: PhoneLook.backdrop
        deep: root.open === 0 ? 0 : root.theme.scale * Gestures.shadeDepth(root.open, root.height / root.theme.scale)
        wide: root.open === 0 ? 0 : root.theme.scale * Gestures.notchWidth(root.open, root.width / root.theme.scale, 1.8)
        // Square again as it reaches the other edge.
        corner: root.theme.px(46) * Math.min(1, 12 * (1 - root.open))
    }

    // A finger on the page itself, up: the page goes with it. Not where cards
    // can be scrolled.
    component Push: Pull {
        onPulled: by => MobileState.pushShade(-by / Phone.height)
        onLifted: vy => MobileState.letShade(vy / Phone.height)
    }

    Item {
        id: window
        readonly property bool whole: root.open > 0.998
        // Short of the rounded corners by as much as they take from what stands 16 in.
        // From below what comes first is round itself and clear of them.
        readonly property real tall: whole ? root.height : Math.max(1, shape.deep - (root.low ? 0 : root.theme.px(12)))
        width: root.across || !whole ? Math.max(1, Math.min(root.width, shape.wide)) : root.width
        x: (root.width - width) / 2; height: tall
        y: root.low ? root.height - height : 0
        clip: !whole

        Item {
            x: -window.x; y: -window.y; width: root.width; height: root.height
            readonly property real shown: Math.max(0, Math.min(1, (root.open - 0.22) / 0.46))
            // What stands on it starts a little nearer the camera, and catches up.
            id: inside
            readonly property real behind: root.theme.scale * (root.low ? 1 : -1) * (1 - root.open)

            StatusRow { width: parent.width; ink: PhoneLook.ink }
            Item {
                id: page
                anchors.fill: parent
                opacity: parent.shown

                ShadePull { anchors.fill: parent }

                // ── What has arrived ────────────────────────────────────────
                Item {
                    id: reading
                    transform: Translate { y: 40 * inside.behind }
                    x: root.theme.px(PhoneLook.edge); width: (root.across ? root.width / 2 : root.width) - 2 * x
                    y: root.theme.px(root.across ? 44 : 54)
                    height: (root.across ? root.height - root.theme.px(24) : controls.y - root.theme.px(12) - root.lifted) - y
                    Push { enabled: !stack.interactive || active }

                    Item {
                        id: head
                        width: parent.width; height: root.theme.px(74)
                        Column {
                            anchors { left: parent.left; leftMargin: root.theme.px(12); right: gear.left; rightMargin: root.theme.px(8); verticalCenter: gear.verticalCenter }
                            Text {
                                width: parent.width; fontSizeMode: Text.HorizontalFit; minimumPixelSize: root.theme.fs(15)
                                text: Time.format("ddd d MMMM"); color: PhoneLook.ink
                                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.card); font.weight: Font.DemiBold; font.letterSpacing: -0.02 * root.theme.fs(PhoneLook.text.card)
                            }
                            Text {
                                visible: text !== ""
                                text: root.hint !== "" ? root.hint : root.batteryLine; color: PhoneLook.second
                                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small); font.weight: Font.Medium
                            }
                        }
                        component Round: TouchButton {
                            id: round
                            property string sign
                            width: root.theme.px(54); height: width; ring: PhoneLook.outline
                            LineSign { anchors.centerIn: parent; width: root.theme.px(23); height: width; name: round.sign; ink: PhoneLook.ink }
                        }
                        Round { id: gear; anchors { right: power.left; rightMargin: root.theme.px(9); verticalCenter: power.verticalCenter } sign: "gear"; name: "Settings"; onTapped: { MobileState.setShade(false); MobileState.settingsAsked("") } }
                        Round { id: power; anchors { right: parent.right; rightMargin: root.theme.px(4) } sign: "power"; name: "Power"; onTapped: MobileState.openSheet("power") }
                    }

                    ListView {
                        id: stack
                        anchors { top: head.bottom; left: parent.left; right: parent.right }
                        height: Math.min(contentHeight, parent.height - head.height)
                        interactive: contentHeight > parent.height - head.height
                        clip: interactive
                        spacing: root.theme.px(PhoneLook.gap)
                        model: ScriptModel { values: MobileNotes.keys }
                        property real dealt: 0
                        Connections { target: MobileNotes; function onKeysChanged() { stack.dealt = Date.now(); if (MobileState.shade === 1) clears.restart() } }
                        delegate: NotificationCard {
                            required property string modelData
                            readonly property var group: MobileNotes.group(modelData)
                            width: stack.width
                            notes: group ? group.notes : []; name: group ? group.name : ""
                            open: MobileNotes.isOpen(modelData)
                            onFolded: MobileNotes.toggle(modelData)
                            // Where one leaves the others close up, and they make room for one that
                            // comes. Only then: a card that opens grows by itself, step by step.
                            property real _y: 0
                            property bool _laid: false
                            onYChanged: {
                                if (_laid && MobileState.shade === 1 && Date.now() - stack.dealt < 100 && y !== _y) { settle.stop(); shift.y += _y - y; settle.start() }
                                _y = y
                            }
                            Component.onCompleted: Qt.callLater(() => { _y = y; _laid = true })
                            transform: Translate { id: shift }
                            NumberAnimation { id: settle; target: shift; property: "y"; to: 0; duration: Motion.notificationShift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.soft }
                        }
                        // Under them all, what can wait. It is in its place at once, and takes its
                        // taps there although a card may still be on its way out of it (a list's cards are at 1).
                        // It is seen once that card has gone.
                        property real clear: 1
                        SequentialAnimation {
                            id: clears
                            PropertyAction { target: stack; property: "clear"; value: 0 }
                            PauseAnimation { duration: Motion.notificationShift / 2 }
                            NumberAnimation { target: stack; property: "clear"; to: 1; duration: Motion.notificationShift / 2 }
                        }
                        footer: Column {
                            z: 2; opacity: stack.clear
                            width: stack.width
                            visible: MobileNotes.clearable.length > 0 && NotificationService.count > 1 || MobileNotes.quiet.length > 0
                            height: visible ? implicitHeight : 0
                            Item {
                                width: parent.width; height: Phone.touch
                                Quiet { visible: MobileNotes.quiet.length > 0; says: MobileNotes.quiet.length + " quiet"; sign: MobileNotes.quietOpen ? "up" : "down"
                                        onTapped: MobileNotes.quietOpen = !MobileNotes.quietOpen }
                                Quiet { anchors.right: parent.right; visible: MobileNotes.clearable.length > 0; says: "Clear all"; onTapped: MobileNotes.clear() }
                            }
                            Repeater {
                                model: MobileNotes.quietOpen ? MobileNotes.quiet : []
                                Item {
                                    id: line
                                    required property var modelData
                                    width: stack.width; height: Phone.touch
                                    Text {
                                        anchors { left: parent.left; right: parent.right; margins: root.theme.px(16); verticalCenter: parent.verticalCenter }
                                        elide: Text.ElideRight; textFormat: Text.PlainText
                                        text: MobileNotes.nameFor(line.modelData) + ": " + line.modelData.summary; color: PhoneLook.second
                                        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small)
                                    }
                                    MouseArea { anchors.fill: parent; onClicked: MobileNotes.open(line.modelData) }
                                }
                            }
                        }
                        boundsBehavior: Flickable.DragOverBounds
                        // Pushed on past its last, all of it goes up.
                        onDragEnded: if (contentY - (originY + contentHeight - height) > root.theme.px(56)) MobileState.setShade(false)
                    }
                    component Quiet: TouchButton {
                        id: quiet
                        property string says
                        property string sign: ""
                        implicitWidth: it.implicitWidth + root.theme.px(32); name: says
                        Row {
                            id: it
                            anchors.centerIn: parent; spacing: root.theme.px(4)
                            Text { text: quiet.says; color: PhoneLook.second; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small); font.weight: Font.DemiBold }
                            LineSign { visible: quiet.sign !== ""; anchors.verticalCenter: parent.verticalCenter; width: root.theme.px(18); height: width; name: quiet.sign; ink: PhoneLook.second }
                        }
                    }
                    // What is scrolled on under the switches goes out softly.
                    Rectangle {
                        anchors { bottom: stack.bottom; left: stack.left; right: stack.right }
                        height: root.theme.px(24); visible: stack.interactive && !stack.atYEnd
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.alpha(PhoneLook.backdrop, 0) }
                            GradientStop { position: 1; color: PhoneLook.backdrop }
                        }
                    }
                    Text {
                        visible: NotificationService.count === 0
                        anchors { horizontalCenter: parent.horizontalCenter; top: head.bottom; topMargin: root.theme.px(26) }
                        text: "Nothing waiting"; color: PhoneLook.second
                        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small); font.weight: Font.Medium
                    }
                }

                // ── The switches ────────────────────────────────────────────
                Item {
                    id: controls
                    transform: Translate { y: 70 * inside.behind }
                    readonly property real gap: root.theme.px(PhoneLook.gap)
                    readonly property real one: (width - 3 * gap) / 4
                    readonly property real two: 2 * one + gap
                    readonly property real low: root.theme.px(70)
                    readonly property real high: root.theme.px(172)
                    readonly property int bars: (BrightnessService.available ? 1 : 0) + (MobileVolume.ready ? 1 : 0)
                    // Nothing playing: the two wide ones stand beside the bars instead.
                    readonly property bool stacked: !player.visible && bars > 0
                    readonly property real above: player.visible || bars > 0 ? high + gap : 0
                    readonly property real wideY: stacked ? 0 : above
                    readonly property real lastY: stacked ? high + gap : above + low + gap
                    width: root.theme.px(387); height: lastY + low
                    x: root.across ? root.width - width - root.theme.px(24) : (root.width - width) / 2
                    y: root.height - height - root.theme.px(34)
                    opacity: root.replying && OskService.open && !root.across ? 0 : 1
                    Push {}

                    PlayerBar { id: player; visible: here; width: controls.bars > 0 ? controls.two : controls.width; height: controls.high }
                    TallSlider {
                        visible: BrightnessService.available
                        x: controls.two + controls.gap; width: MobileVolume.ready ? controls.one : controls.two; height: controls.high
                        sign: "sun"; name: "Brightness"
                        value: Math.sqrt(BrightnessService.value)      // the panel is linear, the eye is not
                        floor: 0.05             // a black screen cannot be turned back up
                        onMoved: v => BrightnessService.set(v * v)
                    }
                    TallSlider {
                        visible: MobileVolume.ready
                        width: BrightnessService.available ? controls.one : controls.two; x: controls.width - width; height: controls.high
                        sign: MobileVolume.muted || MobileVolume.value === 0 ? "mute" : "vol"; name: "Volume"
                        value: MobileVolume.value
                        onMoved: v => MobileVolume.set(v)
                        onSignTapped: MobileVolume.toggleMute()
                    }
                    QuickTile {
                        y: controls.wideY; width: controls.two; height: controls.stacked ? (controls.high - controls.gap) / 2 : controls.low
                        more: "wifi"; enabled: Radios.wifi !== null
                        sign: "wifi"; label: "Wi-Fi"; on: Radios.wifiOn
                        detail: Radios.wifi === null ? "Not working" : !on ? "Off" : Radios.network ? Radios.network.name : "Not connected"
                        onToggled: Radios.toggleWifi()
                    }
                    QuickTile {
                        x: controls.stacked ? 0 : controls.two + controls.gap; width: controls.two
                        y: controls.stacked ? height + controls.gap : controls.wideY; height: controls.stacked ? (controls.high - controls.gap) / 2 : controls.low
                        more: "bluetooth"; enabled: Radios.bluetooth !== null
                        sign: Earbuds.connected ? "buds" : "bt"; label: Earbuds.connected ? "Earbuds" : "Bluetooth"; on: Radios.bluetoothOn
                        detail: Radios.bluetooth === null ? "Not working" : !on ? "Off" : Earbuds.brief || Radios.connected || "Nothing connected"
                        onToggled: Radios.toggleBluetooth()
                    }

                    // Four at a time; the rest are a swipe to the side. Not a ListView: it
                    // keeps the finger that means to push the page up.
                    Item {
                        id: row
                        readonly property var keys: ["torch", "dnd", "saver", "dark", "flight", "data", "night", "awake"].filter(k => controls.has(k))
                        readonly property int count: Math.ceil(keys.length / 4)
                        property int at: 0
                        x: -root.theme.px(12); y: controls.lastY; width: controls.width + 2 * root.theme.px(12); height: controls.low
                        clip: root.across
                        function go(to, speed) { row.at = Math.max(0, Math.min(count - 1, to)); side.run(row.at, speed) }
                        Glide { id: side; role: "release"; epsilon: 0.002 }
                        DragHandler {
                            id: swipe
                            target: null
                            yAxis.enabled: false; enabled: row.count > 1
                            property real speed: 0
                            onActiveTranslationChanged: {
                                if (!active) return
                                const to = row.at - activeTranslation.x / row.width, past = to - Math.max(0, Math.min(row.count - 1, to))
                                speed = -centroid.velocity.x / row.width
                                side.hold(to - 0.7 * past)
                            }
                            onActiveChanged: {
                                if (active) { speed = 0; return }
                                const to = row.at + (speed > 0.8 ? 1 : speed < -0.8 ? -1 : Math.round(side.value - row.at))
                                if (to !== row.at && to >= 0 && to < row.count) Haptics.play("tick")
                                row.go(to, speed)
                            }
                        }
                        // Beside the switches, and on one that can't be used, a
                        // tap is a miss: it is not the background's, which closes.
                        MouseArea { anchors.fill: parent }
                        Repeater {
                            model: row.keys
                            MiniTile {
                                required property string modelData
                                required property int index
                                x: root.theme.px(12) + (index % 4) * (controls.one + controls.gap) + (Math.floor(index / 4) - side.value) * row.width
                                width: controls.one
                                visible: x > -width && x < row.width
                                sign: controls.signs[modelData][0]; name: controls.signs[modelData][1]; on: controls.isOn(modelData)
                                enabled: modelData !== "night" || CompositorService.nightLightError === ""
                                onTapped: { Haptics.play("tick"); controls.flip(modelData, on) }
                                onHeld: { root.hint = name + (on ? " is on" : " is off"); hinted.restart() }
                            }
                        }
                    }
                    Row {
                        visible: row.count > 1
                        anchors { horizontalCenter: parent.horizontalCenter; top: row.bottom; topMargin: root.theme.px(7) }
                        spacing: root.theme.px(6)
                        Repeater {
                            model: row.count
                            Rectangle { required property int index; width: root.theme.px(5); height: width; radius: width / 2
                                        color: PhoneLook.ink; opacity: index === row.at ? 1 : 0.35 }
                        }
                    }
                    readonly property var signs: ({ torch: ["torch", "Torch"], dnd: ["moon", "Do not disturb"], saver: ["leaf", "Battery saver"], dark: ["dark", "Dark look"],
                                                    flight: ["plane", "Flight mode"], data: ["cell", "Mobile data"], night: ["night", "Night light"], awake: ["cup", "Keep awake"] })
                    function has(k) {
                        return k === "torch" ? Torch.available : k === "data" ? Radios.modem
                             : k === "night" ? CompositorService.nightLightSupported : true
                    }
                    function isOn(k) {
                        switch (k) {
                        case "torch":  return Torch.on
                        case "dnd":    return ShellState.dnd
                        case "saver":  return PowerProfileService.current === "power-saver"
                        case "dark":   return WallpaperService.mode === "dark"
                        case "flight": return ShellState.airplane
                        case "data":   return Radios.dataOn
                        case "night":  return CompositorService.nightLightActive
                        default:       return ShellState.caffeine
                        }
                    }
                    function flip(k, on) {
                        switch (k) {
                        case "torch":  Torch.toggle(); break
                        case "dnd":    ShellState.dnd = !on; break
                        case "saver":  PowerProfileService.setProfile(on ? "balanced" : "power-saver"); break
                        case "dark":   WallpaperService.setMode(on ? "light" : "dark"); break
                        case "flight": Radios.toggleAirplane(); break
                        case "data":   Radios.toggleData(); break
                        case "night":  CompositorService.setNightLight(!on); break
                        default:       ShellState.caffeine = !on
                        }
                    }
                }
            }
        }
    }
}
