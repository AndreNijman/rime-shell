import QtQuick
import Quickshell.Io
import "../"
import "../services"
import "../components/controls"
import "../components"
import "../services/network"

// BluetoothTab — bluetooth device management.
// _btPowered tracks adapter state; overlay shows when off.
// Scan disabled while adapter is off.

Item {
    id: root

    // How tall this tab wants to be — the header block (49) and its content —
    // as WifiTab reports it (UI/UX Phase 17). The panel sized every other tab
    // to a fixed 648 px, most of it empty.
    readonly property real preferredHeight: 49 + devCol.height + (logic.scanning ? 90 : 0)
    // Set by NetworkPane: the panel has finished opening. Refreshes wait for it
    // (UI/UX Phase 22 — no process starts, no list rebuilt, under the pour).
    property bool settled: false
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    BluetoothLogic { id: logic; looking: root.settled && Popups.networkOpen && root.visible }

    function _glyph(t) {
        switch(t){
            case "headphone": return "󰋋"
            case "speaker":   return "󰓃"
            case "keyboard":  return "󰌌"
            case "mouse":     return "󰍽"
            case "phone":     return "󰄜"
            case "laptop":    return "󰌢"
            case "watch":     return "󰢗"
            case "gamepad":   return "󰊖"
            case "tv":        return "󰔮"
            default:          return "󰂯"
        }
    }

    Connections {
        target: Popups
        function onNetworkOpenChanged() {
            if (Popups.networkOpen && root.visible) {
                logic.pairingMac  = ""
                logic.removeMac   = ""
                logic.removingMac = ""
                logic.actionMac   = ""
            }
        }
    }

    // ── Keyboard (UI/UX roadmap v3 Phase 21) ────────────────────────────────
    // The device list is ONE Tab stop: Up and Down move a highlight over the
    // paired devices then the available ones, Return does what the row's own
    // button does (connect/disconnect, or pair). Tab from the list reaches the
    // highlighted row's buttons, which are Tab stops only while it is
    // highlighted, so a list of many devices is not many times that in stops.
    property string _curMac: ""
    readonly property var _rowMacs: logic.paired.map(function (d) { return d.mac })
                                     .concat(logic.available.map(function (d) { return d.mac }))
    function _stepRow(d) {
        const list = root._rowMacs
        if (list.length === 0) return
        const i = list.indexOf(root._curMac)
        root._curMac = i < 0 ? list[d > 0 ? 0 : list.length - 1]
                             : list[Math.max(0, Math.min(list.length - 1, i + d))]
    }
    function _rowFor(mac) {
        for (let i = 0; i < pairedRows.count; i++) {
            const r = pairedRows.itemAt(i)
            if (r && r.device.mac === mac) return r
        }
        for (let i = 0; i < availRows.count; i++) {
            const r = availRows.itemAt(i)
            if (r && r.device.mac === mac) return r
        }
        return null
    }

    // ── Scan rings ────────────────────────────────────────────────────────────
    component ScanRings: Item {
        id: ringsRoot
        property string centerGlyph: "󰂯"
        property int    glyphSize:   18
        Repeater {
            model: 4
            delegate: Rectangle {
                required property int index
                anchors.centerIn: parent
                width: ringsRoot.width; height: ringsRoot.width; radius: ringsRoot.width / 2
                color: "transparent"
                border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.80)
                border.width: 1.5; opacity: 0; scale: 0.08
                SequentialAnimation {
                    running: logic.scanning && Motion.ambient; alwaysRunToEnd: true; loops: Animation.Infinite
                    PauseAnimation { duration: index * Motion.scanStagger }
                    ParallelAnimation {
                        NumberAnimation { property: "scale";   from: 0.08; to: 1.0; duration: Motion.scanPeriod; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
                        NumberAnimation { property: "opacity"; from: 0.80; to: 0.0; duration: Motion.scanPeriod; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
                    }
                }
            }
        }
        Text {
            anchors.centerIn: parent; text: ringsRoot.centerGlyph; font.pixelSize: ringsRoot.glyphSize
            color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.55)
            SequentialAnimation on opacity {
                running: logic.scanning && Motion.ambient; alwaysRunToEnd: true; loops: Animation.Infinite
                NumberAnimation { to: 0.20; duration: Motion.pulseHalf; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.80; duration: Motion.pulseHalf; easing.type: Easing.InOutSine }
            }
        }
    }

    // ── Device row ────────────────────────────────────────────────────────────
    component DeviceRow: Item {
        id: dRow
        required property var  device
        required property bool isPaired

        readonly property bool isConnected:     device.connected
        readonly property bool inAction:        logic.actionMac   === device.mac || Earbuds.moving && Earbuds.address === device.mac
        readonly property bool inRemove:        logic.removingMac === device.mac
        readonly property bool isPairingOpen:   logic.pairingMac  === device.mac
        readonly property bool isRemovePending: logic.removeMac   === device.mac

        width: parent?.width ?? 0
        height: baseRow.height + expandArea.height

        // Highlighted by the keyboard: its buttons join the Tab order.
        readonly property bool keyed: root._curMac === device.mac
        readonly property bool open: isRemovePending || isPairingOpen
        // The row's default action for Return on the list as well: connect or
        // disconnect a paired device, pair (without a PIN) an available one.
        function primary() {
            if (dRow.inAction || dRow.inRemove) return
            if (dRow.isPaired) {
                dRow.isConnected ? logic.disconnect(dRow.device.mac) : logic.connect(dRow.device.mac)
            } else {
                logic.removeMac = ""; logic.pairingMac = ""; logic.pair(dRow.device.mac, "")
            }
        }
        Accessible.role: Accessible.ListItem
        Accessible.name: device.name + (isConnected ? ", connected" : isPaired ? ", paired" : "")
        // Escape closes this row's own panel (the remove question, PIN entry)
        // and hands the keys back to the list; with nothing open it passes on,
        // and the pane closes.
        Keys.onEscapePressed: function (event) {
            if (!dRow.open) { event.accepted = false; return }
            logic.removeMac = ""; logic.pairingMac = ""
            root._curMac = dRow.device.mac
            devFlick.forceActiveFocus()
        }

        Rectangle {
            // Borderless at rest; only the connected row carries a fill
            // (UI/UX roadmap v3 Phase 17 — rows read as list items, not cards).
            anchors.fill: parent; radius: theme.radiusS
            color: dRow.isConnected
                ? Theme.surfaceSelected
                : rowHov.hovered && !dRow.isPaired ? Theme.surfaceHover(Theme.background) : "transparent"
            Behavior on color { MotionColor { role: "state" } }
        }
        Rectangle {
            anchors.fill: parent; anchors.margins: -3
            radius: theme.cornerRadius + 3
            color: "transparent"; border.width: 2; border.color: Theme.accentText
            visible: dRow.keyed && devFlick.activeFocus && InputModality.keyboard
        }

        Item {
            id: baseRow
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: 50

            Text {
                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                text: root._glyph(dRow.device.iconType); font.pixelSize: theme.fs(18)
                color: dRow.isConnected ? Theme.active
                    : (dRow.inAction || dRow.inRemove) ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.5) : Theme.textTertiary
                Behavior on color { MotionColor { role: "state" } }
            }

            Column {
                anchors { left: parent.left; leftMargin: 44; verticalCenter: parent.verticalCenter }
                spacing: 3
                Text {
                    text: dRow.device.name; font.pixelSize: theme.fs(13)
                    font.weight: dRow.isConnected ? Font.Medium : Font.Normal
                    color: dRow.isConnected ? Theme.text : Theme.textSecondary
                    width: 160; elide: Text.ElideRight
                }
                Text {
                    visible: dRow.isConnected || dRow.inAction || dRow.inRemove
                    text: dRow.inRemove ? "Removing…" : dRow.inAction ? "Working…" : "Connected"
                    font.pixelSize: theme.fs(10)
                    color: (dRow.inAction || dRow.inRemove) ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.55) : Theme.active
                }
            }

            Row {
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 6

                // Spinner
                Text {
                    visible: dRow.inAction || dRow.inRemove
                    text: "○"; font.pixelSize: theme.fs(15); color: Theme.active
                    anchors.verticalCenter: parent.verticalCenter
                    SequentialAnimation on opacity {
                        running: (dRow.inAction || dRow.inRemove) && Motion.ambient; alwaysRunToEnd: true; loops: Animation.Infinite
                        NumberAnimation { to: 0.15; duration: Motion.pulseHalf }
                        NumberAnimation { to: 1.0;  duration: Motion.pulseHalf }
                    }
                }

                // Paired: connect/disconnect — one action style (UI/UX Phase 17).
                // The row's subtitle already says "Connected", so the connected
                // state is a "Disconnect" button rather than a filled pill with a dot.
                RimePressable {
                    id: togBtn
                    visible: dRow.isPaired && !dRow.inAction && !dRow.inRemove
                    anchors.verticalCenter: parent.verticalCenter
                    width: togLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS
                    hitMargin: 2
                    activeFocusOnTab: dRow.keyed || dRow.open
                    Accessible.name: (dRow.isConnected ? "Disconnect " : "Connect ") + dRow.device.name
                    // The button hides while the action runs; the keys go back to the list.
                    onActivated: { dRow.isConnected ? logic.disconnect(dRow.device.mac) : logic.connect(dRow.device.mac); devFlick.forceActiveFocus() }
                    // On the selected row: Theme.surfaceOnSelected (roles.js says why).
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: togBtn.tint(dRow.isConnected ? Theme.surfaceOnSelected : Theme.surfaceHigh); Behavior on color { MotionColor { role: "state" } } }
                    Text { id: togLbl; anchors.centerIn: parent; text: dRow.isConnected ? "Disconnect" : "Connect"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                    RimeFocusRing { target: togBtn }
                }

                // Paired: remove — opens the confirmation below; same non-destructive
                // action style as everything else (the destructive fill lives on the
                // confirmation's own Remove button).
                RimePressable {
                    id: rmBtn
                    visible: dRow.isPaired && !dRow.inAction && !dRow.inRemove
                    anchors.verticalCenter: parent.verticalCenter
                    width: rmLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS
                    hitMargin: 2
                    activeFocusOnTab: dRow.keyed || dRow.open
                    Accessible.name: "Remove " + dRow.device.name
                    onActivated: { logic.pairingMac = ""; logic.removeMac = dRow.isRemovePending ? "" : dRow.device.mac }
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: rmBtn.tint(dRow.isConnected ? Theme.surfaceOnSelected : Theme.surfaceHigh); Behavior on color { MotionColor { role: "state" } } }
                    Text { id: rmLbl; anchors.centerIn: parent; text: "Remove"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                    RimeFocusRing { target: rmBtn }
                }

                // Available: Pair + PIN icon
                Row {
                    visible: !dRow.isPaired && !dRow.inAction
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    RimePressable {
                        id: pairBtn
                        width: pairLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS
                        hitMargin: 2
                        activeFocusOnTab: dRow.keyed || dRow.open
                        Accessible.name: "Pair with " + dRow.device.name
                        // The row loses this button once pairing starts; the keys go back to the list.
                        onActivated: { logic.removeMac = ""; logic.pairingMac = ""; logic.pair(dRow.device.mac, ""); devFlick.forceActiveFocus() }
                        Rectangle { anchors.fill: parent; radius: parent.radius; color: pairBtn.tint(Theme.surfaceHigh); Behavior on color { MotionColor {} } }
                        Text { id: pairLbl; anchors.centerIn: parent; text: "Pair"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                        RimeFocusRing { target: pairBtn }
                    }

                    RimePressable {
                        id: pinBtn
                        width: 24; height: 28; radius: 6; anchors.verticalCenter: parent?.verticalCenter
                        hitMargin: 4
                        activeFocusOnTab: dRow.keyed || dRow.open
                        Accessible.name: dRow.isPairingOpen ? "Close PIN entry for " + dRow.device.name : "Enter PIN for " + dRow.device.name
                        onActivated: {
                            logic.removeMac  = ""
                            logic.pairingMac = dRow.isPairingOpen ? "" : dRow.device.mac
                            if (!dRow.isPairingOpen) Qt.callLater(function() { pinInput.forceActiveFocus() })
                            else pinInput.text = ""
                        }
                        Rectangle { anchors.fill: parent; radius: parent.radius; color: pinBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10) : dRow.isPairingOpen ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04); border.color: dRow.isPairingOpen ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.30) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09); border.width: 1; Behavior on color { MotionColor { role: "state" } } }
                        Text { anchors.centerIn: parent; text: "󰌾"; font.pixelSize: theme.fs(12); color: dRow.isPairingOpen ? Theme.active : pinBtn.hovered ? Theme.textPrimary : Theme.textTertiary; Behavior on color { MotionColor { role: "state" } } }
                        RimeFocusRing { target: pinBtn }
                    }
                }
            }
        }

        // Expandable
        Item {
            id: expandArea
            anchors { top: baseRow.bottom; left: parent.left; right: parent.right }
            clip: true
            height: dRow.isRemovePending ? removeRow.implicitHeight + 16 : dRow.isPairingOpen ? pinRow.implicitHeight + 16 : 0
            Behavior on height { MotionMove { role: "surfaceEnterSmall" } }

            // Remove confirmation
            Item {
                id: removeRow
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 8 }
                implicitHeight: 32
                opacity: dRow.isRemovePending ? 1 : 0
                Behavior on opacity { MotionFade {} }
                Rectangle {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    radius: 8; color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b,0.06); border.color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b,0.22); border.width: 1
                    Row {
                        anchors.centerIn: parent; spacing: 12
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Remove this device?"; font.pixelSize: theme.fs(11); color: Theme.textSecondary }
                        RimePressable {
                            id: cxBtn
                            width: cxLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS; hitMargin: 2
                            Accessible.name: "Keep " + dRow.device.name
                            onActivated: { logic.removeMac = ""; rmBtn.forceActiveFocus() }
                            Rectangle { anchors.fill: parent; radius: parent.radius; color: cxBtn.tint(Theme.surfaceHigh); Behavior on color { MotionColor {} } }
                            Text { id: cxLbl; anchors.centerIn: parent; text: "Cancel"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                            RimeFocusRing { target: cxBtn }
                        }
                        // The one destructive action in this pane — Theme.dangerFill,
                        // matching every other confirm-to-delete button in the shell.
                        RimePressable {
                            id: rxBtn
                            width: rxLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS; hitMargin: 2
                            Accessible.name: "Remove " + dRow.device.name
                            onActivated: { logic.remove(dRow.device.mac); devFlick.forceActiveFocus() }
                            Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.dangerFill }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius; color: Theme.dangerFillHover
                                opacity: rxBtn.hovered || rxBtn.pressed ? 1 : 0
                                Behavior on opacity { MotionFade {} }
                            }
                            Text { id: rxLbl; anchors.centerIn: parent; text: "Remove"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.fixedLight }
                            RimeFocusRing { target: rxBtn }
                        }
                    }
                }
            }

            // PIN row
            Item {
                id: pinRow
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 8 }
                implicitHeight: pinCol.implicitHeight
                opacity: dRow.isPairingOpen ? 1 : 0
                Behavior on opacity { MotionFade {} }
                Column {
                    id: pinCol
                    anchors { left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8 }
                    spacing: 6
                    Text { width: parent.width; text: "Legacy PIN pairing — enter the PIN shown on your device"; font.pixelSize: theme.fs(10); color: Theme.textTertiary; wrapMode: Text.WordWrap }
                    Row {
                        width: parent.width; spacing: 8
                        Rectangle {
                            width: parent.width - pairConfBtn.width - parent.spacing; height: 32; radius: 8
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                            border.color: pinInput.activeFocus ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.55) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                            border.width: 1; Behavior on border.color { MotionColor { role: "state" } }
                            Text { anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            text: "PIN (optional)…"; font.pixelSize: theme.fs(12); color: Theme.textTertiary; visible: pinInput.text === "" }
                            TextInput {
                                id: pinInput
                                activeFocusOnTab: true
                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                verticalAlignment: TextInput.AlignVCenter; color: Theme.text
                                font.pixelSize: theme.fs(12); font.family: "JetBrains Mono"
                                inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhSensitiveData; maximumLength: 8
                                selectionColor: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.35); clip: true
                                Keys.onReturnPressed: logic.pair(dRow.device.mac, text)
                            }
                        }
                        RimePressable {
                            id: pairConfBtn; width: pairConfLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS
                            Accessible.name: "Pair with " + dRow.device.name
                            // Pairing clears _pairingMac and collapses this row; the keys go back to the list.
                            onActivated: { logic.pair(dRow.device.mac, pinInput.text); devFlick.forceActiveFocus() }
                            Rectangle { anchors.fill: parent; radius: parent.radius; color: pairConfBtn.tint(Theme.surfaceHigh); Behavior on color { MotionColor {} } }
                            Text { id: pairConfLbl; anchors.centerIn: parent; text: "Pair"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                            RimeFocusRing { target: pairConfBtn }
                        }
                    }
                }
            }
        }

        onIsPairingOpenChanged: { if (!isPairingOpen) pinInput.text = "" }
        HoverHandler { id: rowHov; enabled: !dRow.isPaired }
    }

    // ── Main layout ───────────────────────────────────────────────────────────
    Column {
        anchors.fill: parent; spacing: 0

        // Header
        Item {
            width: parent.width; height: 40

            Text { anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
            text: "Bluetooth"; font.pixelSize: theme.fs(15); font.weight: Font.Bold; color: Theme.text }

            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 8

                // Power toggle — borderless, state layer only (UI/UX Phase 17)
                RimePressable {
                    id: pwrBtn
                    width: 32; height: 32; radius: 8
                    Accessible.name: logic.btPowered ? "Turn Bluetooth off" : "Turn Bluetooth on"
                    onActivated: logic.setPower(!logic.btPowered)
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: pwrBtn.stateLayer() }
                    Text {
                        anchors.centerIn: parent; text: "󰐥"; font.pixelSize: theme.fs(14)   // the gear's own icon font, so both sit on one line
                        // Genuine state colour: accent while off (inviting it back on),
                        // a hover preview of the disable while on.
                        color: !logic.btPowered ? Theme.active : pwrBtn.hovered ? Theme.danger : Theme.iconDefault
                        Behavior on color { MotionColor { role: "state" } }
                    }
                    RimeFocusRing { target: pwrBtn }
                }

                // Settings — blueman-manager
                RimePressable {
                    id: setBtn
                    width: 32; height: 32; radius: 8
                    Accessible.name: "Bluetooth device manager"
                    onActivated: { logic.openSettings() }
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: setBtn.stateLayer() }
                    Text { anchors.centerIn: parent; text: "󰒓"; font.pixelSize: theme.fs(14); color: setBtn.hovered ? Theme.textPrimary : Theme.iconDefault; Behavior on color { MotionColor {} } }
                    RimeFocusRing { target: setBtn }
                }

                // Scan / Stop — one action style (UI/UX Phase 17): scanning is a
                // real running state, so it takes the same ON treatment as the
                // VPN Kill Switch (surfaceSelected + accentText); the pulsing dot
                // is genuine state, the same class as the header refresh spin.
                RimePressable {
                    id: scanBtn
                    width: scanRow.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS
                    hitMargin: 2
                    interactive: logic.btPowered
                    Accessible.name: logic.scanning ? "Stop scanning" : "Scan for devices"
                    onActivated: logic.startScan()
                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: logic.scanning ? scanBtn.tint(Theme.surfaceSelected) : scanBtn.tint(Theme.surfaceHigh)
                        Behavior on color { MotionColor { role: "state" } }
                    }
                    Row {
                        id: scanRow; anchors.centerIn: parent; spacing: 7
                        Rectangle {
                            width: 7; height: 7; radius: 4; anchors.verticalCenter: parent.verticalCenter
                            color: logic.scanning ? Theme.accentText : Theme.textSecondary
                            Behavior on color { MotionColor { role: "state" } }
                            SequentialAnimation on opacity {
                                running: logic.scanning && Motion.ambient; alwaysRunToEnd: true; loops: Animation.Infinite; NumberAnimation { to: 0.15; duration: Motion.pulseHalf }
                                NumberAnimation { to: 1.0; duration: Motion.pulseHalf }
                            }
                        }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: logic.scanning ? "Stop" : "Scan"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: logic.scanning ? Theme.accentText : Theme.textPrimary; Behavior on color { MotionColor { role: "state" } } }
                    }
                    RimeFocusRing { target: scanBtn }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) }
        Item      { width: parent.width; height: 8 }

        // Scan animation strip
        Item {
            width: parent.width; height: logic.scanning ? 90 : 0; clip: true
            Behavior on height { MotionMove { role: "surfaceEnterSmall" } }
            ScanRings { anchors.centerIn: parent; width: 52; height: 52; centerGlyph: "󰂯"; glyphSize: 14 }
            Text { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 }
            text: "Scanning for devices…"; font.pixelSize: theme.fs(10); color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.50) }
        }

        Flickable {
            id: devFlick
            width: parent.width
            height: parent.height - 49 - (logic.scanning ? 90 : 0)
            contentWidth: width; contentHeight: devCol.height
            clip: true; boundsBehavior: Flickable.StopAtBounds
            Behavior on height { MotionMove { role: "surfaceEnterSmall" } }
            activeFocusOnTab: root._rowMacs.length > 0
            Accessible.role: Accessible.List
            Accessible.name: "Bluetooth devices"
            onActiveFocusChanged: if (activeFocus && root._rowMacs.indexOf(root._curMac) < 0) root._stepRow(1)
            Keys.onPressed: function (event) {
                InputModality.key(event)
                if      (event.key === Qt.Key_Down) root._stepRow(1)
                else if (event.key === Qt.Key_Up)   root._stepRow(-1)
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    const row = root._rowFor(root._curMac)
                    if (row) row.primary()
                } else return
                event.accepted = true
                // Keep the highlighted row in view.
                const r = root._rowFor(root._curMac)
                if (r) {
                    const top = r.mapToItem(devCol, 0, 0).y
                    if (top < devFlick.contentY) devFlick.contentY = top
                    else if (top + r.height > devFlick.contentY + devFlick.height)
                        devFlick.contentY = top + r.height - devFlick.height
                }
            }

            Column {
                id: devCol; width: parent.width; height: implicitHeight; spacing: 4

                EarbudsPanel { width: devCol.width - 26; x: 12; topPadding: 4; bottomPadding: 12; looking: root.settled && Popups.networkOpen && root.visible }

                Item { width: parent.width; height: visible ? pLbl.implicitHeight + 4 : 0; visible: logic.paired.length > 0
                    SectionLabel { id: pLbl; text: "PAIRED" } }

                Repeater {
                    id: pairedRows
                    model: logic.paired
                    delegate: DeviceRow { required property var modelData; width: devCol.width - 2; x: 1; device: modelData; isPaired: true }
                }

                Item { width: parent.width; height: 10; visible: logic.paired.length > 0 && logic.available.length > 0 }

                Item { width: parent.width; height: visible ? aLbl.implicitHeight + 4 : 0; visible: logic.available.length > 0
                    SectionLabel { id: aLbl; text: logic.scanning ? "DISCOVERED" : "AVAILABLE" } }

                Repeater {
                    id: availRows
                    model: logic.available
                    delegate: DeviceRow { required property var modelData; width: devCol.width - 2; x: 1; device: modelData; isPaired: false }
                }

                // Empty state
                Item {
                    width: parent.width; height: 120
                    visible: !logic.scanning && logic.allDevices.length === 0 && logic.btPowered
                    // The shared empty state (UI/UX Phase 17).
                    EmptyState {
                        anchors.centerIn: parent; width: parent.width * 0.8
                        glyph: "󰂯"
                        title: "No devices found"
                        hint: "Scan to find devices nearby."
                    }
                }

                Item { width: parent.width; height: 8 }
            }
        }
    }

    // ── Bluetooth off overlay — anchors.fill + topMargin, no overflow ─────────
    Item {
        anchors { fill: parent; topMargin: 49 }
        visible: !logic.btPowered
        z: 2

        Rectangle { anchors.fill: parent; color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.95) }

        Column {
            anchors.centerIn: parent; spacing: 16
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰂲"; font.pixelSize: theme.fs(42); color: Theme.textTertiary }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Bluetooth is off"; font.pixelSize: theme.fs(14); font.weight: Font.Medium; color: Theme.textTertiary }
            RimePressable {
                id: onBtn
                anchors.horizontalCenter: parent.horizontalCenter
                width: enableRow.implicitWidth + 24; height: 34; radius: 17
                Accessible.name: "Turn Bluetooth on"
                onActivated: logic.setPower(true)
                Rectangle {
                    anchors.fill: parent; radius: parent.radius
                    color: onBtn.hovered ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.22) : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.12)
                    border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.40); border.width: 1
                    Behavior on color { MotionColor {} }
                }
                Row { id: enableRow; anchors.centerIn: parent; spacing: 8
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "󰂯"; font.pixelSize: theme.fs(14); color: Theme.active }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Turn On"; font.pixelSize: theme.fs(12); font.weight: Font.Medium; color: Theme.active }
                }
                RimeFocusRing { target: onBtn }
            }
        }
    }
}
