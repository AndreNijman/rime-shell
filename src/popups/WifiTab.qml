import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../components/controls"
import "../components"
import "../services/network"

// WifiTab
// Connect → attempt without credentials → on failure expand fields inline.
// Enterprise (802.1X) networks get a username field and are saved as a
// PEAP/MSCHAPv2 profile; nmcli autoconnects it afterwards — the common
// school/university setup. Exotic EAP configs remain available via nmtui.
// Off overlay is a direct child of root Item (z:2), not inside Column — no overflow.

Item {
    id: root

    // How tall this tab wants to be: the header block (title row, divider,
    // gap: 49) and the list. The panel sizes its body to it (UI/UX Phase 17,
    // brief §F.4) instead of a fixed 648 px with most of it empty.
    readonly property real preferredHeight: 49 + contentCol.height
    // Set by NetworkPane: the panel has finished opening. Refreshes wait for it
    // (UI/UX Phase 22 — no process starts, no list rebuilt, under the pour).
    property bool settled: false
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    WifiLogic { id: logic; looking: root.settled && Popups.networkOpen }

    // ── Processes ─────────────────────────────────────────────────────────────

    // ── Keyboard (UI/UX roadmap v3 Phase 21) ────────────────────────────────
    // The network list is ONE Tab stop: Up and Down move a highlight over the
    // connected network then the available ones, Return does what the row's
    // own button does (connect, or retry with what was typed). Tab from the
    // list reaches the highlighted row's buttons, which are Tab stops only
    // while it is highlighted, so a list of twenty networks is not sixty stops.
    property string _curSsid: ""
    readonly property var _rowSsids: (logic.current ? [logic.current.ssid] : [])
                                     .concat(logic.available.map(function (n) { return n.ssid }))
    function _stepRow(d) {
        const list = root._rowSsids
        if (list.length === 0) return
        const i = list.indexOf(root._curSsid)
        root._curSsid = i < 0 ? list[d > 0 ? 0 : list.length - 1]
                              : list[Math.max(0, Math.min(list.length - 1, i + d))]
    }
    function _rowFor(ssid) {
        if (currentRow.visible && currentRow.net.ssid === ssid) return currentRow
        for (let i = 0; i < availRows.count; i++) {
            const r = availRows.itemAt(i)
            if (r && r.net.ssid === ssid) return r
        }
        return null
    }

    // ── Components ────────────────────────────────────────────────────────────

    component ScanRings: Item {
        id: ringsRoot
        property string centerGlyph: "󰤨"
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

    component SignalBars: Item {
        id: barsRoot
        required property int signal
        width: 18; height: 14
        Row {
            anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; spacing: 2
            Repeater {
                model: 4
                delegate: Rectangle {
                    required property int index
                    width: 3; height: 4 + index * 3; radius: 1; anchors.bottom: parent?.bottom
                    readonly property bool lit: {
                        switch (index) {
                            case 0: return barsRoot.signal > 0
                            case 1: return barsRoot.signal > 25
                            case 2: return barsRoot.signal > 50
                            case 3: return barsRoot.signal > 75
                        }; return false
                    }
                    color: lit ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.85) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                    Behavior on color { MotionColor { role: "state" } }
                }
            }
        }
    }

    component NetworkRow: Item {
        id: netRow
        required property var  net
        required property bool isCurrent
        // Never for the placeholder the connected row shows while nothing is
        // connected (ssid ""): "" === _expandSsid's resting "" made it EXPANDED,
        // and on every scan and every open it pulled focus into its own hidden
        // password field (measured, UI/UX Phase 21) — the keyboard lost the list.
        readonly property bool real:            net.ssid !== ""
        readonly property bool isForgetPending: real && logic.forgetSsid   === net.ssid
        readonly property bool isExpanded:      real && logic.expandSsid   === net.ssid
        readonly property bool isConnecting:    real && logic.connectingTo === net.ssid
        readonly property bool needsPassword:   !!logic.needsPassword[net.ssid]
        property bool _showPass: false
        width: parent?.width ?? 0
        height: baseRow.height + expandArea.height

        // Highlighted by the keyboard: its buttons join the Tab order.
        readonly property bool keyed: real && root._curSsid === net.ssid
        readonly property bool open: isForgetPending || isExpanded
        // The Connect button's action, for Return on the list as well.
        function primary() {
            if (netRow.isCurrent || netRow.isConnecting) return
            logic.forgetSsid = ""
            if (netRow.isExpanded && passInput.text !== "") {
                if (netRow.net.enterprise) {
                    if (userInput.text !== "")
                        logic.connectEnterprise(netRow.net.ssid, userInput.text, passInput.text)
                } else {
                    logic.connectWithPassword(netRow.net.ssid, passInput.text)
                }
            } else {
                logic.connectFirst(netRow.net.ssid)
            }
        }
        Accessible.role: Accessible.ListItem
        Accessible.name: net.ssid + (isCurrent ? ", connected" : needsPassword ? ", password required" : "")
        // Escape closes this row's own panel (the password, the forget
        // question) and hands the keys back to the list; with nothing open it
        // passes on, and the pane closes.
        Keys.onEscapePressed: function (event) {
            if (!netRow.open) { event.accepted = false; return }
            logic.forgetSsid = ""; logic.expandSsid = ""
            root._curSsid = netRow.net.ssid
            flick.forceActiveFocus()
        }

        Rectangle {
            // Borderless at rest; only the connected row carries a fill
            // (UI/UX roadmap v3 Phase 17 — rows read as list items, not cards).
            anchors.fill: parent; radius: theme.radiusS
            color: netRow.isCurrent
                ? Theme.surfaceSelected
                : rHov.hovered ? Theme.surfaceHover(Theme.background) : "transparent"
            Behavior on color { MotionColor { role: "state" } }
        }
        Rectangle {
            anchors.fill: parent; anchors.margins: -3
            radius: theme.cornerRadius + 3
            color: "transparent"; border.width: 2; border.color: Theme.accentText
            visible: netRow.keyed && flick.activeFocus && InputModality.keyboard
        }

        Item {
            id: baseRow
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: 48

            Column {
                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 3
                Text {
                    text: netRow.net.ssid; font.pixelSize: theme.fs(13)
                    font.weight: netRow.isCurrent ? Font.Medium : Font.Normal
                    color: netRow.isCurrent ? Theme.textPrimary : Theme.textSecondary
                    width: 170; elide: Text.ElideRight
                }
                Text {
                    visible: netRow.needsPassword && !netRow.isCurrent
                    text: netRow.net.enterprise ? "Enterprise login required" : "Password required"
                    font.pixelSize: theme.fs(10)
                    color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b,0.80)
                }
                Text { visible: netRow.isCurrent; text: "Connected"; font.pixelSize: theme.fs(10); color: Theme.active }
            }

            Row {
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 6

                Text {
                    visible: netRow.net.secured && !netRow.isCurrent
                    text: "󰌾"; font.pixelSize: theme.fs(11); color: Theme.textTertiary
                    anchors.verticalCenter: parent.verticalCenter
                }
                Item {
                    width: 22; height: 16; anchors.verticalCenter: parent.verticalCenter
                    SignalBars { anchors.centerIn: parent; signal: netRow.net.signal }
                }
                Item {
                    visible: netRow.isConnecting; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter
                    Text {
                        anchors.centerIn: parent; text: "○"; font.pixelSize: theme.fs(14); color: Theme.active
                        SequentialAnimation on opacity {
                            running: netRow.isConnecting && Motion.ambient; alwaysRunToEnd: true; loops: Animation.Infinite
                            NumberAnimation { to: 0.2; duration: Motion.pulseHalf }
                            NumberAnimation { to: 1.0; duration: Motion.pulseHalf }
                        }
                    }
                }
                // Disconnect — same action style as Connect/Forget (UI/UX Phase 17)
                RimePressable {
                    id: disBtn
                    visible: netRow.isCurrent
                    anchors.verticalCenter: parent.verticalCenter
                    width: disLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS
                    hitMargin: 2
                    activeFocusOnTab: netRow.keyed || netRow.open
                    Accessible.name: "Disconnect from " + netRow.net.ssid
                    // The row goes when it disconnects; the keys go back to the list.
                    onActivated: { logic.disconnect(); flick.forceActiveFocus() }
                    // On the selected row: Theme.surfaceOnSelected (roles.js says why).
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: disBtn.tint(Theme.surfaceOnSelected); Behavior on color { MotionColor {} } }
                    Text { id: disLbl; anchors.centerIn: parent; text: "Disconnect"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                    RimeFocusRing { target: disBtn }
                }
                // Forget — opens the confirmation below; the destructive action
                // lives on that confirmation's own Forget button, not here.
                RimePressable {
                    id: forBtn
                    visible: netRow.isCurrent
                    anchors.verticalCenter: parent.verticalCenter
                    width: forLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS
                    hitMargin: 2
                    activeFocusOnTab: netRow.keyed || netRow.open
                    Accessible.name: "Forget " + netRow.net.ssid
                    onActivated: logic.forgetSsid = netRow.isForgetPending ? "" : netRow.net.ssid
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: forBtn.tint(Theme.surfaceOnSelected); Behavior on color { MotionColor { role: "state" } } }
                    Text { id: forLbl; anchors.centerIn: parent; text: "Forget"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                    RimeFocusRing { target: forBtn }
                }
                // Connect
                RimePressable {
                    id: conBtn
                    visible: !netRow.isCurrent && !netRow.isConnecting
                    anchors.verticalCenter: parent.verticalCenter
                    width: connectLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS
                    hitMargin: 2
                    activeFocusOnTab: netRow.keyed || netRow.open
                    Accessible.name: (netRow.isExpanded ? "Retry " : "Connect to ") + netRow.net.ssid
                    // The button goes once the row connects; the keys go back to the list
                    // (a row that asks for a password takes them for its field instead).
                    onActivated: { netRow.primary(); flick.forceActiveFocus() }
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: conBtn.tint(Theme.surfaceHigh); Behavior on color { MotionColor {} } }
                    Text { id: connectLbl; anchors.centerIn: parent; text: netRow.isExpanded ? "Retry" : "Connect"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                    RimeFocusRing { target: conBtn }
                }
            }
        }

        Item {
            id: expandArea
            anchors { top: baseRow.bottom; left: parent.left; right: parent.right }
            clip: true
            height: netRow.isForgetPending ? forgetRow.implicitHeight + 16 : netRow.isExpanded ? passRow.implicitHeight + 16 : 0
            Behavior on height { MotionMove { role: "surfaceEnterSmall" } }

            Item {
                id: forgetRow
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 8 }
                implicitHeight: 32
                opacity: netRow.isForgetPending ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { MotionFade {} }
                Rectangle {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    radius: 8; color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b,0.07)
                    border.color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b,0.22); border.width: 1
                    Row {
                        anchors.centerIn: parent; spacing: 12
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Forget this network?"; font.pixelSize: theme.fs(11); color: Theme.textSecondary }
                        RimePressable {
                            id: cfBtn
                            width: cfLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS; hitMargin: 2
                            Accessible.name: "Keep " + netRow.net.ssid
                            onActivated: { logic.forgetSsid = ""; forBtn.forceActiveFocus() }
                            Rectangle { anchors.fill: parent; radius: parent.radius; color: cfBtn.tint(Theme.surfaceHigh); Behavior on color { MotionColor {} } }
                            Text { id: cfLbl; anchors.centerIn: parent; text: "Cancel"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
                            RimeFocusRing { target: cfBtn }
                        }
                        // The one destructive action in this pane — Theme.dangerFill,
                        // matching every other confirm-to-delete button in the shell.
                        RimePressable {
                            id: ffBtn
                            width: ffLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS; hitMargin: 2
                            Accessible.name: "Forget " + netRow.net.ssid
                            onActivated: { logic.forget(netRow.net.ssid); flick.forceActiveFocus() }
                            Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.dangerFill }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius; color: Theme.dangerFillHover
                                opacity: ffBtn.hovered || ffBtn.pressed ? 1 : 0
                                Behavior on opacity { MotionFade {} }
                            }
                            Text { id: ffLbl; anchors.centerIn: parent; text: "Forget"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.fixedLight }
                            RimeFocusRing { target: ffBtn }
                        }
                    }
                }
            }

            Item {
                id: passRow
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 8 }
                implicitHeight: netRow.net.enterprise ? 80 : 40
                opacity: netRow.isExpanded ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { MotionFade {} }
                Column {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    spacing: 8
                    // Username — enterprise (802.1X) networks only
                    Rectangle {
                        // Rows for saved-but-not-scanned networks can arrive
                        // without an `enterprise` field at all, and assigning
                        // undefined to a bool is a hard warning.
                        visible: netRow.net?.enterprise ?? false
                        width: parent.width; height: visible ? 32 : 0; radius: 8
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                        border.color: userInput.activeFocus ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.55) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                        border.width: 1; Behavior on border.color { MotionColor { role: "state" } }
                        Text { anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        text: "Username…"; font.pixelSize: theme.fs(12); color: Theme.textTertiary; visible: userInput.text === "" }
                        TextInput {
                            id: userInput
                            activeFocusOnTab: true
                            anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; top: parent.top; bottom: parent.bottom }
                            verticalAlignment: TextInput.AlignVCenter; color: Theme.text; font.pixelSize: theme.fs(12)
                            selectionColor: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.35); clip: true
                            Keys.onReturnPressed: { if (text.length > 0 && passInput.text.length > 0) logic.connectEnterprise(netRow.net.ssid, text, passInput.text) }
                        }
                    }
                    Rectangle {
                        width: parent.width; height: 32; radius: 8
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                        border.color: passInput.activeFocus ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.55) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                        border.width: 1; Behavior on border.color { MotionColor { role: "state" } }
                        Text { anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        text: "Password…"; font.pixelSize: theme.fs(12); color: Theme.textTertiary; visible: passInput.text === "" }
                        TextInput {
                            id: passInput
                            activeFocusOnTab: true
                            // Updated anchors to make room for the eye button
                            anchors { left: parent.left; leftMargin: 10; right: eyeBtn.left; rightMargin: 6; top: parent.top; bottom: parent.bottom }
                            verticalAlignment: TextInput.AlignVCenter; color: Theme.text; font.pixelSize: theme.fs(12)
                            // Toggle echoMode based on state
                            inputMethodHints: Qt.ImhSensitiveData
                            echoMode: netRow._showPass ? TextInput.Normal : TextInput.Password
                            selectionColor: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.35); clip: true
                            Keys.onReturnPressed: {
                                if (text.length === 0) return
                                if (netRow.net.enterprise) {
                                    if (userInput.text.length > 0) logic.connectEnterprise(netRow.net.ssid, userInput.text, text)
                                } else {
                                    logic.connectWithPassword(netRow.net.ssid, text)
                                }
                            }
                        }

                        // Added Show Password Button
                        RimePressable {
                            id: eyeBtn
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: 28; height: 28; radius: 6; hitMargin: 2
                            focusOnPress: false
                            Accessible.name: netRow._showPass ? "Hide password" : "Show password"
                            onActivated: netRow._showPass = !netRow._showPass
                            Rectangle { anchors.fill: parent; radius: parent.radius; color: eyeBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent" }
                            Text { 
                                anchors.centerIn: parent
                                text: netRow._showPass ? "" : ""
                                font.pixelSize: theme.fs(13)
                                color: netRow._showPass ? Theme.active : Theme.textTertiary 
                            }
                            RimeFocusRing { target: eyeBtn }
                        }
                    }
                }
            }

            onVisibleChanged: { if (visible && netRow.isExpanded) Qt.callLater(function() { (netRow.net.enterprise ? userInput : passInput).forceActiveFocus() }) }
        }

        onIsExpandedChanged: {
            if (isExpanded) Qt.callLater(function() { (netRow.net.enterprise ? userInput : passInput).forceActiveFocus() })
            else { passInput.text = ""; userInput.text = "" }
        }

        HoverHandler { id: rHov; enabled: !netRow.isCurrent }
    }

    // ── Layout — Column fills root, overlay is z:2 sibling ───────────────────
    Column {
        anchors.fill: parent; spacing: 0

        Item {
            width: parent.width; height: 40
            Text { anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
            text: "Wi-Fi"; font.pixelSize: theme.fs(15); font.weight: Font.Bold; color: Theme.text }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 8

                // Header icon trio — borderless, state layer only (UI/UX Phase 17)
                RimePressable {
                    id: pwrBtn
                    width: 32; height: 32; radius: 8
                    Accessible.name: logic.wifiEnabled ? "Turn Wi-Fi off" : "Turn Wi-Fi on"
                    onActivated: logic.setWifiEnabled(!logic.wifiEnabled)
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: pwrBtn.stateLayer() }
                    Text {
                        anchors.centerIn: parent; text: "󰐥"; font.pixelSize: theme.fs(14)
                        // Genuine state colour: accent while off (inviting it back on),
                        // a hover preview of the disable while on.
                        color: !logic.wifiEnabled ? Theme.active : pwrBtn.hovered ? Theme.danger : Theme.iconDefault
                        Behavior on color { MotionColor { role: "state" } }
                    }
                    RimeFocusRing { target: pwrBtn }
                }

                RimePressable {
                    id: setBtn
                    width: 32; height: 32; radius: 8
                    Accessible.name: "Network settings in a terminal"
                    onActivated: { logic.openSettings() }
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: setBtn.stateLayer() }
                    Text { anchors.centerIn: parent; text: "󰒓"; font.pixelSize: theme.fs(14); color: setBtn.hovered ? Theme.textPrimary : Theme.iconDefault; Behavior on color { MotionColor {} } }
                    RimeFocusRing { target: setBtn }
                }

                RimePressable {
                    id: rfBtn
                    width: 32; height: 32; radius: 8
                    interactive: logic.wifiEnabled
                    Accessible.name: "Scan for networks"
                    onActivated: if (!logic.scanning) logic.scan(true)
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: rfBtn.stateLayer() }
                    Text {
                        id: rfIcon; anchors.centerIn: parent; text: "󰑐"; font.pixelSize: theme.fs(15)
                        // Genuine state colour: dimmed accent while the spin runs.
                        color: logic.scanning ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.4) : (rfBtn.hovered ? Theme.textPrimary : Theme.iconDefault)
                        Behavior on color { MotionColor { role: "state" } }
                        RotationAnimator { target: rfIcon; from: 0; to: 360; duration: Motion.spinPeriod; loops: Animation.Infinite; running: logic.scanning && Motion.loops; easing.type: Easing.Linear }
                    }
                    RimeFocusRing { target: rfBtn }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) }
        Item      { width: parent.width; height: 8 }

        Flickable {
            id: flick; width: parent.width; height: parent.height - 49
            contentWidth: width; contentHeight: contentCol.height; clip: true; boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: root._rowSsids.length > 0
            Accessible.role: Accessible.List
            Accessible.name: "Wi-Fi networks"
            onActiveFocusChanged: if (activeFocus && root._rowSsids.indexOf(root._curSsid) < 0) root._stepRow(1)
            Keys.onPressed: function (event) {
                InputModality.key(event)
                if      (event.key === Qt.Key_Down) root._stepRow(1)
                else if (event.key === Qt.Key_Up)   root._stepRow(-1)
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    const row = root._rowFor(root._curSsid)
                    if (row) row.primary()
                } else return
                event.accepted = true
                // Keep the highlighted row in view.
                const r = root._rowFor(root._curSsid)
                if (r) {
                    const top = r.mapToItem(contentCol, 0, 0).y
                    if (top < flick.contentY) flick.contentY = top
                    else if (top + r.height > flick.contentY + flick.height)
                        flick.contentY = top + r.height - flick.height
                }
            }
            Column {
                id: contentCol; width: flick.width; height: implicitHeight; spacing: 4

                Item { width: parent.width; height: visible ? sLbl1.implicitHeight + 4 : 0; visible: logic.current !== null
                    SectionLabel { id: sLbl1; text: "CONNECTED" } }

                NetworkRow { id: currentRow; visible: logic.current !== null; width: parent.width - 2; x: 1; net: logic.current ?? { ssid: "", signal: 0, secured: false, inUse: true }; isCurrent: true }

                Item { width: parent.width; height: 10; visible: logic.current !== null && logic.available.length > 0 }

                Item { width: parent.width; height: visible ? sLbl2.implicitHeight + 4 : 0; visible: logic.available.length > 0
                    SectionLabel { id: sLbl2; text: "AVAILABLE" } }

                Repeater {
                    id: availRows
                    model: logic.available
                    delegate: NetworkRow { required property var modelData; width: contentCol.width - 2; x: 1; net: modelData; isCurrent: false }
                }

                Item {
                    width: parent.width; height: 160
                    visible: !logic.scanning && logic.networks.length === 0 && logic.wifiEnabled
                    // The shared empty state (UI/UX Phase 17).
                    EmptyState {
                        anchors.centerIn: parent; width: parent.width * 0.8
                        glyph: "󰤭"
                        title: "No networks found"
                        hint: "Nothing in range. Scan again from the header."
                    }
                }

                Item {
                    width: parent.width; height: 160
                    visible: logic.scanning && logic.networks.length === 0
                    ScanRings { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 }
                    width: 96; height: 96; centerGlyph: "󰤨"; glyphSize: 18 }
                    Text { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                    text: "Scanning…"; font.pixelSize: theme.fs(11); color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.5) }
                }

                Item { width: parent.width; height: 8 }
            }
        }
    }

    // ── WiFi off overlay — covers list area only, stops at parent bounds ─────
    Item {
        anchors {
            fill:      parent
            topMargin: 49   // below header 40 + divider 1 + gap 8
        }
        visible: !logic.wifiEnabled
        z: 2

        Rectangle { anchors.fill: parent; color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.95) }

        Column {
            anchors.centerIn: parent; spacing: 16
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰤭"; font.pixelSize: theme.fs(42); color: Theme.outlineStrong }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Wi-Fi is off"; font.pixelSize: theme.fs(14); font.weight: Font.Medium; color: Theme.textTertiary }
            RimePressable {
                id: onBtn
                anchors.horizontalCenter: parent.horizontalCenter
                width: wfEnRow.implicitWidth + 24; height: 34; radius: 17
                Accessible.name: "Turn Wi-Fi on"
                onActivated: logic.setWifiEnabled(true)
              Rectangle {
                anchors.fill: parent; radius: parent.radius
                color: onBtn.hovered ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.22) : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.12)
                border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.40); border.width: 1
                Behavior on color { MotionColor {} }
              }
                Row { id: wfEnRow; anchors.centerIn: parent; spacing: 8
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "󰤨"; font.pixelSize: theme.fs(14); color: Theme.active }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Turn On"; font.pixelSize: theme.fs(12); font.weight: Font.Medium; color: Theme.active }
                }
                RimeFocusRing { target: onBtn }
            }
        }
    }
}
