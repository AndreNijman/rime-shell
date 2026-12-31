import QtQuick
import Quickshell.Io
import "../"
import "../components/controls"
import "../components"
import "../services/network"

// VPNTab — the VPN page of the network pane. What it does, and how, is
// services/network/VpnLogic.qml.

Item {
    id: root

    // How tall this tab wants to be — the header block (49) and its content —
    // as WifiTab reports it (UI/UX Phase 17). The panel sized every other tab
    // to a fixed 648 px, most of it empty.
    readonly property real preferredHeight: 49 + conCol.height
    // Set by NetworkPane: the panel has finished opening. Refreshes wait for it
    // (UI/UX Phase 22 — no process starts, no list rebuilt, under the pour).
    property bool settled: false
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    VpnLogic { id: logic; looking: root.settled && Popups.networkOpen && root.visible }

    // ── Keyboard (UI/UX roadmap v3 Phase 21) ────────────────────────────────
    // The connection list is ONE Tab stop: Up and Down move a highlight over
    // every WireGuard connection (active first, then available) and then the
    // sing-box row last — the same top-to-bottom order Phase 17 put on
    // screen — Return does what the row's own click does (connect,
    // disconnect, or toggle the tunnel). A list of many connections is not
    // that many stops.
    property string _curKey: ""
    readonly property var _rowKeys: logic.connections.filter(function (c) { return c.active }).map(function (c) { return c.name })
        .concat(logic.connections.filter(function (c) { return !c.active }).map(function (c) { return c.name }))
        .concat(["__singbox"])
    function _stepRow(d) {
        const list = root._rowKeys
        if (list.length === 0) return
        const i = list.indexOf(root._curKey)
        root._curKey = i < 0 ? list[d > 0 ? 0 : list.length - 1]
                             : list[Math.max(0, Math.min(list.length - 1, i + d))]
    }
    function _rowFor(key) {
        if (key === "__singbox") return sbRow
        for (let i = 0; i < activeRows.count; i++) {
            const r = activeRows.itemAt(i)
            if (r && r.con.name === key) return r
        }
        for (let i = 0; i < availRows.count; i++) {
            const r = availRows.itemAt(i)
            if (r && r.con.name === key) return r
        }
        return null
    }

    // ── Layout ────────────────────────────────────────────────────────────────
    Column {
        anchors.fill: parent; spacing: 0

        // Header
        Item {
            width: parent.width; height: 40

            Text {
                anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
                text: "VPN"; font.pixelSize: theme.fs(15); font.weight: Font.Bold; color: Theme.text
            }

            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 8

                // Kill switch — a real toggle (UI/UX Phase 17): ON is
                // surfaceSelected + accentText, same as a selected row; OFF is
                // the one action-button style everything else in this pane uses.
                RimePressable {
                    id: ksBtn
                    height: theme.controlStandard; radius: theme.radiusS
                    width: ksRow.implicitWidth + 18
                    hitMargin: 2
                    Accessible.name: logic.killSwitch ? "Turn off kill switch" : "Turn on kill switch"
                    Accessible.checkable: true
                    Accessible.checked: logic.killSwitch
                    onActivated: logic.toggleKillSwitch()
                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: logic.killSwitch ? ksBtn.tint(Theme.surfaceSelected) : ksBtn.tint(Theme.surfaceHigh)
                        Behavior on color { MotionColor { role: "state" } }
                    }

                    Row {
                        id: ksRow; anchors.centerIn: parent; spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰒃"; font.pixelSize: theme.fs(13)
                            color: logic.killSwitch ? Theme.accentText : Theme.textPrimary
                            Behavior on color { MotionColor { role: "state" } }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Kill Switch"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium
                            color: logic.killSwitch ? Theme.accentText : Theme.textPrimary
                            Behavior on color { MotionColor { role: "state" } }
                        }
                    }
                    RimeFocusRing { target: ksBtn }
                }

                // Refresh — borderless, state layer only (UI/UX Phase 17)
                RimePressable {
                    id: rfBtn
                    width: 32; height: 32; radius: 8
                    Accessible.name: "Refresh VPN connections"
                    onActivated: if (!logic.loading) logic.refresh()
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: rfBtn.stateLayer() }
                    Text {
                        id: rfIcon; anchors.centerIn: parent; text: "󰑐"; font.pixelSize: theme.fs(15)
                        // Genuine state colour: dimmed accent while the spin runs.
                        color: logic.loading ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.4) : (rfBtn.hovered ? Theme.textPrimary : Theme.iconDefault)
                        Behavior on color { MotionColor { role: "state" } }
                        RotationAnimator {
                            target: rfIcon; from: 0; to: 360; duration: Motion.spinPeriod
                            loops: Animation.Infinite; running: logic.loading && Motion.loops
                            easing.type: Easing.Linear
                        }
                    }
                    RimeFocusRing { target: rfBtn }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) }
        Item      { width: parent.width; height: 8 }

        // Connection list
        Flickable {
            id: flick
            width: parent.width; height: parent.height - 49
            contentWidth: width; contentHeight: conCol.height
            clip: true; boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: root._rowKeys.length > 0
            Accessible.role: Accessible.List
            Accessible.name: "VPN connections"
            onActiveFocusChanged: if (activeFocus && root._rowKeys.indexOf(root._curKey) < 0) root._stepRow(1)
            Keys.onPressed: function (event) {
                InputModality.key(event)
                if      (event.key === Qt.Key_Down) root._stepRow(1)
                else if (event.key === Qt.Key_Up)   root._stepRow(-1)
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    const row = root._rowFor(root._curKey)
                    if (row) row.primary()
                } else return
                event.accepted = true
                // Keep the highlighted row in view.
                const r = root._rowFor(root._curKey)
                if (r) {
                    const top = r.mapToItem(conCol, 0, 0).y
                    if (top < flick.contentY) flick.contentY = top
                    else if (top + r.height > flick.contentY + flick.height)
                        flick.contentY = top + r.height - flick.height
                }
            }

            Column {
                id: conCol; width: parent.width; height: implicitHeight; spacing: 6

                // ── Active section (UI/UX Phase 17: ACTIVE, then AVAILABLE,
                // then TUNNEL — the connection you are on belongs at the top) ──
                Item {
                    width: parent.width; height: visible ? aLbl.implicitHeight + 4 : 0
                    visible: logic.connections.some(function(c) { return c.active })
                    SectionLabel { id: aLbl; text: "ACTIVE" }
                }

                Repeater {
                    id: activeRows
                    model: logic.connections.filter(function(c) { return c.active })
                    delegate: VPNRow {
                        required property var modelData
                        width: conCol.width - 2; x: 1; con: modelData
                    }
                }

                Item {
                    width: parent.width; height: 6
                    visible: logic.connections.some(function(c) { return c.active })
                          && logic.connections.some(function(c) { return !c.active })
                }

                // Available section
                Item {
                    width: parent.width; height: visible ? iLbl.implicitHeight + 4 : 0
                    visible: logic.connections.some(function(c) { return !c.active })
                    SectionLabel { id: iLbl; text: "AVAILABLE" }
                }

                Repeater {
                    id: availRows
                    model: logic.connections.filter(function(c) { return !c.active })
                    delegate: VPNRow {
                        required property var modelData
                        width: conCol.width - 2; x: 1; con: modelData
                    }
                }

                // Empty state
                Item {
                    width: parent.width; height: 180
                    visible: !logic.loading && logic.connections.length === 0
                    // The shared empty state (UI/UX Phase 17).
                    EmptyState {
                        anchors.centerIn: parent; width: parent.width * 0.8
                        glyph: "󰦝"
                        title: "No WireGuard connections"
                        hint: "Import a config to get started:"
                        command: "nmcli con import type wireguard file <conf>"
                    }
                }

                // Loading state
                Item {
                    width: parent.width; height: 80
                    visible: logic.loading && logic.connections.length === 0
                    Column {
                        anchors.centerIn: parent; spacing: 8
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "○"; font.pixelSize: theme.fs(20); color: Theme.active
                            SequentialAnimation on opacity {
                                running: (logic.loading && logic.connections.length === 0) && Motion.ambient
                                // Finish the current beat when gated off, so it rests at its
                                // end value instead of freezing mid-fade (Reduce Motion mid-pulse).
                                alwaysRunToEnd: true
                                loops:   Animation.Infinite
                                NumberAnimation { to: 0.15; duration: Motion.pulseHalf }
                                NumberAnimation { to: 1.0;  duration: Motion.pulseHalf }
                            }
                        }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Loading…"; font.pixelSize: theme.fs(11); color: Theme.textTertiary }
                    }
                }

                Item { width: parent.width; height: 6 }

                // ── Tunnel section — sing-box. Always last: a dedicated backend
                // rather than a WireGuard peer, so it never competes with ACTIVE/
                // AVAILABLE for the top of the list (UI/UX Phase 17). ──────────
                Item {
                    width: parent.width; height: tLbl.implicitHeight + 4
                    SectionLabel { id: tLbl; text: "TUNNEL" }
                }

                // sing-box row
                Item {
                    id: sbRow
                    width: conCol.width - 2; x: 1; height: 54

                    // Highlighted by the keyboard; Return activates it via primary().
                    readonly property bool keyed: root._curKey === "__singbox"
                    // The row's own click action, for Return on the list as well.
                    function primary() {
                        if (logic.sbBusy) return
                        logic.sbActive ? logic.sbDisconnect() : logic.sbConnect()
                    }
                    Accessible.role: Accessible.ListItem
                    Accessible.name: "sing-box" + (logic.sbBusy
                        ? (logic.sbActive ? ", disconnecting" : ", connecting")
                        : (logic.sbActive ? ", connected" : ", disconnected"))

                    Rectangle {
                        // Borderless at rest; only the active tunnel carries a fill
                        // (UI/UX roadmap v3 Phase 17 — rows read as list items, not cards).
                        id: sbCard; anchors.fill: parent; radius: theme.radiusS
                        color: logic.sbActive
                            ? Theme.surfaceSelected
                            : sbHov.hovered ? Theme.surfaceHover(Theme.background) : "transparent"
                        Behavior on color { MotionColor { role: "state" } }
                    }
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -3
                        radius: theme.cornerRadius + 3
                        color: "transparent"; border.width: 2; border.color: Theme.accentText
                        visible: sbRow.keyed && flick.activeFocus && InputModality.keyboard
                    }

                    Row {
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 12

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰖂"; font.pixelSize: theme.fs(20)
                            color: logic.sbActive
                                ? Theme.active
                                : logic.sbBusy
                                    ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.5)
                                    : Theme.textTertiary
                            Behavior on color { MotionColor { role: "state" } }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter; spacing: 4

                            Row {
                                spacing: 8
                                Text {
                                    text: "sing-box"; font.pixelSize: theme.fs(13)
                                    font.weight: logic.sbActive ? Font.Medium : Font.Normal
                                    color: logic.sbActive ? Theme.text : Theme.textSecondary
                                }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: sbTag.implicitWidth + 10; height: 15; radius: 4
                                    color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.10)
                                    border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.25)
                                    border.width: 1
                                    Text {
                                        id: sbTag; anchors.centerIn: parent
                                        text: "VLESS · Reality"; font.pixelSize: theme.fs(8)
                                        font.family: "JetBrains Mono"
                                        color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.7)
                                    }
                                }
                            }
                            Text {
                                font.pixelSize: theme.fs(10)
                                text: logic.sbBusy
                                    ? (logic.sbActive ? "Disconnecting…" : "Connecting…")
                                    : logic.sbActive
                                        ? ("Connected" + (logic.sbEgress !== "" ? "  ·  " + logic.sbEgress : ""))
                                        : "Disconnected"
                                color: logic.sbBusy
                                    ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.60)
                                    : logic.sbActive ? Theme.active : Theme.textTertiary
                                Behavior on color { MotionColor { role: "state" } }
                            }
                        }
                    }

                    // Right: busy spinner only — the row's own fill and subtitle
                    // already carry the connected/disconnected state, so the bare
                    // status dot next to them was redundant (UI/UX Phase 17).
                    Item {
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        width: 28; height: 28

                        Text {
                            anchors.centerIn: parent; visible: logic.sbBusy
                            text: "○"; font.pixelSize: theme.fs(16); color: Theme.active
                            SequentialAnimation on opacity {
                                running: logic.sbBusy && Motion.ambient; alwaysRunToEnd: true; loops: Animation.Infinite
                                NumberAnimation { to: 0.15; duration: Motion.pulseHalf }
                                NumberAnimation { to: 1.0;  duration: Motion.pulseHalf }
                            }
                        }
                    }

                    HoverHandler { id: sbHov; cursorShape: Qt.PointingHandCursor }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !logic.sbBusy
                        onClicked: sbRow.primary()
                    }
                    RowAction {
                        visible: !logic.sbBusy
                        connected: logic.sbActive; target: "sing-box"; keyed: sbRow.keyed
                        onGo: sbRow.primary()
                    }
                }

                Item { width: parent.width; height: 8 }
            }
        }
    }

    // ── VPN connection row ────────────────────────────────────────────────────
    component VPNRow: Item {
        id: vRow
        required property var con   // { name, active, busy }
        height: 54

        property bool _wasActive: false
        onConChanged: {
            if (con.active && !_wasActive) pulseAnim.restart()
            _wasActive = con.active
        }

        // Highlighted by the keyboard; Return activates it via primary().
        readonly property bool keyed: root._curKey === vRow.con.name
        // The row's own click action, for Return on the list as well.
        function primary() {
            if (vRow.con.busy) return
            vRow.con.active ? logic.disconnect(vRow.con.name) : logic.connect(vRow.con.name)
        }
        Accessible.role: Accessible.ListItem
        Accessible.name: vRow.con.name + (vRow.con.busy
            ? (vRow.con.active ? ", disconnecting" : ", connecting")
            : (vRow.con.active ? ", connected" : ", disconnected"))

        // Card background — borderless at rest; only the active connection
        // carries a fill (UI/UX roadmap v3 Phase 17 — rows read as list
        // items, not cards).
        Rectangle {
            id: card; anchors.fill: parent; radius: theme.radiusS
            color: vRow.con.active
                ? Theme.surfaceSelected
                : vHov.hovered ? Theme.surfaceHover(Theme.background) : "transparent"
            Behavior on color { MotionColor { role: "state" } }

            SequentialAnimation {
                id: pulseAnim; running: false
                ColorAnimation { target: card; to: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.30); duration: Motion.micro }
                ColorAnimation { target: card; to: Theme.surfaceSelected; duration: Motion.settle; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
            }
        }
        Rectangle {
            anchors.fill: parent; anchors.margins: -3
            radius: theme.cornerRadius + 3
            color: "transparent"; border.width: 2; border.color: Theme.accentText
            visible: vRow.keyed && flick.activeFocus && InputModality.keyboard
        }

        Row {
            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 12

            // Shield glyph
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰦝"; font.pixelSize: theme.fs(20)
                color: vRow.con.active
                    ? Theme.active
                    : vRow.con.busy
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.5)
                        : Theme.textTertiary
                Behavior on color { MotionColor { role: "state" } }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter; spacing: 4

                Text {
                    text: vRow.con.name; font.pixelSize: theme.fs(13)
                    font.weight: vRow.con.active ? Font.Medium : Font.Normal
                    color: vRow.con.active ? Theme.text : Theme.textSecondary
                    width: 160; elide: Text.ElideRight
                }
                Text {
                    font.pixelSize: theme.fs(10)
                    text: vRow.con.busy
                        ? (vRow.con.active ? "Disconnecting…" : "Connecting…")
                        : vRow.con.active ? "Connected" : "Disconnected"
                    color: vRow.con.busy
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.60)
                        : vRow.con.active ? Theme.active : Theme.textTertiary
                    Behavior on color { MotionColor { role: "state" } }
                }
            }
        }

        // Right: busy spinner only — the row's own fill and subtitle already
        // carry the connected/disconnected state (UI/UX Phase 17).
        Item {
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            width: 28; height: 28

            Text {
                anchors.centerIn: parent; visible: vRow.con.busy
                text: "○"; font.pixelSize: theme.fs(16); color: Theme.active
                SequentialAnimation on opacity {
                    running: vRow.con.busy && Motion.ambient; alwaysRunToEnd: true; loops: Animation.Infinite
                    NumberAnimation { to: 0.15; duration: Motion.pulseHalf }
                    NumberAnimation { to: 1.0;  duration: Motion.pulseHalf }
                }
            }
        }

        HoverHandler { id: vHov; cursorShape: Qt.PointingHandCursor }
        MouseArea {
            anchors.fill: parent
            enabled: !vRow.con.busy
            onClicked: vRow.primary()
        }
        RowAction {
            visible: !vRow.con.busy
            connected: vRow.con.active; target: vRow.con.name; keyed: vRow.keyed
            onGo: vRow.primary()
        }
    }

    // The row's verb as a button, the same one Wi-Fi's rows carry (UI/UX Phase
    // 17, one action style). The whole row still toggles on a click and on
    // Return in the list; this says what that click does — with the status dot
    // gone, nothing on an idle row did. The busy spinner takes its place while
    // the tunnel moves. On the connected (selected) row its fill is
    // Theme.surfaceOnSelected (roles.js says why).
    component RowAction: RimePressable {
        id: act
        property bool   connected: false
        property string target:    ""
        property bool   keyed:     false
        signal go()
        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
        width: actLbl.implicitWidth + 20; height: theme.controlStandard; radius: theme.radiusS
        hitMargin: 2
        activeFocusOnTab: act.keyed
        Accessible.name: (act.connected ? "Disconnect " : "Connect ") + act.target
        onActivated: { act.go(); flick.forceActiveFocus() }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: act.tint(act.connected ? Theme.surfaceOnSelected : Theme.surfaceHigh); Behavior on color { MotionColor {} } }
        Text { id: actLbl; anchors.centerIn: parent; text: act.connected ? "Disconnect" : "Connect"; font.pixelSize: theme.typeCaption; font.weight: Font.Medium; color: Theme.textPrimary }
        RimeFocusRing { target: act }
    }
}
