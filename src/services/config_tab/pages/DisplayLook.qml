import QtQuick
import "../../../"
import "../../../theme"
import "../../"
import "../../system"
import "../"
import "../arrange.js" as Arrange
import "../../../components"
import "../../../components/controls"
import "../../../components/config"

// Displays in the new look (SettingsLook). The draft, the apply and its count
// down are DisplayService's and DisplayPage's, as in the classic look; this
// adds the picture the displays are dragged in, and has the brightness and the
// night light beside them.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0

    readonly property var outs: DisplayService.draft
    readonly property bool some: root.outs.length > 0
    // The one set up below the picture.
    property string chosen: ""
    // Reads the panel again, and asks the other screens for theirs once.
    Component.onCompleted: BrightnessService.refresh()
    readonly property string sel: root.outs.some(o => o.name === root.chosen) ? root.chosen
                                : root.some ? root.outs[0].name : ""

    function called(o) {
        if (/^(eDP|LVDS|DSI)/i.test(o.name)) return "Laptop"
        return o.model && o.model !== "" && root.outs.filter(p => p.model === o.model).length === 1 ? o.model : o.name
    }
    function _put(at) {
        for (const n in at) {
            const o = root.outs.find(p => p.name === n)
            if (Math.round(o.x || 0) !== at[n][0]) DisplayService.stage(n, "x", at[n][0])
            if (Math.round(o.y || 0) !== at[n][1]) DisplayService.stage(n, "y", at[n][1])
        }
    }
    // A display that changed its size, or was put somewhere, goes to the
    // nearest place where it touches another and covers none.
    function settle(name, x, y) {
        const o = root.outs.find(p => p.name === name)
        if (!o || o.enabled === false) return
        const p = Arrange.snap(root.outs, name, x === undefined ? o.x || 0 : x, y === undefined ? o.y || 0 : y)
        root._put(Arrange.place(root.outs, name, p[0], p[1]))
    }
    function stage(name, field, value) {
        DisplayService.stage(name, field, value)
        if (field !== "adaptive_sync") root.settle(name)
    }

    CfgSection {
        title: ""
        shown: DisplayService.lastNotice !== ""
        CfgRow {
            art: "info"
            label: "Since last time"
            description: DisplayService.lastNotice
            CfgButton { art: "x"; hint: "Dismiss"; ghost: true; onClicked: DisplayService.lastNotice = "" }
        }
    }

    CfgSection {
        title: "Displays"
        shown: !root.some
        CfgRow {
            label: DisplayService.loaded ? "No screens found" : "Looking for screens…"
            description: DisplayService.loaded ? (SettingsLook.says(DisplayService.lastError) || "This session does not tell Rime which screens are connected.") : ""
            CfgButton { art: "up"; label: "Look again"; enabled: DisplayService.loaded; onClicked: DisplayService.refresh() }
        }
    }

    CfgSection {
        title: "Arrangement"
        shown: root.some

        Item {
            width: parent.width
            height: area.height + theme.px(32)
            Rectangle {
                id: area
                y: theme.px(16)
                width: parent.width
                height: theme.px(250)
                radius: theme.px(12)
                color: Qt.darker(SettingsLook.card, 2)
                clip: true
                Accessible.role: Accessible.Grouping
                Accessible.name: "Arrangement"

                property string dragged: ""
                readonly property var now: Arrange.fit(root.outs, area.width, area.height, theme.px(120), theme.px(44), 0.115 * theme.scale)
                // Held while one is dragged: the others must not move under it.
                property var view: area.now
                onNowChanged: if (area.dragged === "") area.view = area.now
                onDraggedChanged: if (area.dragged === "") area.view = area.now

                Repeater {
                    model: root.outs.length
                    delegate: RimePressable {
                        id: disp
                        required property int index
                        readonly property var out: root.outs[disp.index] || ({ name: "", enabled: false })
                        readonly property var box: Arrange.box(disp.out)
                        readonly property bool on: disp.out.enabled !== false
                        readonly property bool picked: root.sel === disp.out.name
                        readonly property bool held: area.dragged !== "" && area.dragged === disp.out.name
                        property real dx: 0
                        property real dy: 0
                        x: disp.box.x * area.view.z + area.view.ox + disp.dx
                        y: disp.box.y * area.view.z + area.view.oy + disp.dy
                        width: disp.box.w * area.view.z
                        height: disp.box.h * area.view.z
                        z: disp.held ? 3 : 0
                        opacity: disp.on ? 1 : 0.35
                        radius: theme.px(9)
                        pressedScale: 1
                        Behavior on x { enabled: !disp.held; MotionMove { role: "page" } }
                        Behavior on y { enabled: !disp.held; MotionMove { role: "page" } }
                        Behavior on width { MotionMove { role: "page" } }
                        Behavior on height { MotionMove { role: "page" } }

                        Accessible.name: root.called(disp.out) + ", at " + disp.box.x + ", " + disp.box.y + ". Arrow keys move it"
                        Accessible.checkable: true
                        Accessible.checked: disp.picked
                        onActivated: root.chosen = disp.out.name

                        function nudge(dx, dy, e) {
                            root.chosen = disp.out.name
                            const p = Arrange.step(root.outs, disp.out.name, dx, dy, e.modifiers & Qt.ShiftModifier ? 10 : 100)
                            root._put(Arrange.place(root.outs, disp.out.name, p[0], p[1]))
                            e.accepted = true
                        }
                        Keys.onLeftPressed:  e => disp.nudge(-1, 0, e)
                        Keys.onRightPressed: e => disp.nudge(1, 0, e)
                        Keys.onUpPressed:    e => disp.nudge(0, -1, e)
                        Keys.onDownPressed:  e => disp.nudge(0, 1, e)

                        LookPicture {
                            anchors.fill: parent
                            height: parent.height
                            radius: disp.radius
                            drawnWidth: theme.px(420)
                            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, disp.picked ? 0.47 : disp.hovered ? 0.52 : 0.65); Behavior on color { MotionColor {} } }
                            Column {
                                anchors.centerIn: parent
                                width: parent.width - theme.px(12)
                                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                       text: root.called(disp.out); textFormat: Text.PlainText
                                       font.family: Theme.fontUi; font.pixelSize: theme.fs(13.5); font.weight: Font.DemiBold; color: Theme.fixedLight }
                                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                       text: disp.on ? disp.box.w + " × " + disp.box.h : "Off"
                                       font.family: Theme.fontUi; font.pixelSize: theme.fs(12); color: Theme.fixedLight; opacity: 0.82 }
                            }
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: disp.radius
                            color: "transparent"
                            border.width: disp.picked ? 2 : 1
                            border.color: disp.picked ? SettingsLook.accent : Qt.alpha(Theme.fixedLight, 0.18)
                        }
                        RimeFocusRing { target: disp }

                        DragHandler {
                            id: drag
                            target: null
                            enabled: disp.on && root.outs.length > 1
                            cursorShape: active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            onActiveChanged: {
                                if (active) { root.chosen = disp.out.name; area.dragged = disp.out.name; return }
                                const z = area.view.z, x = disp.box.x + disp.dx / z, y = disp.box.y + disp.dy / z
                                area.dragged = ""
                                disp.dx = 0; disp.dy = 0
                                root.settle(disp.out.name, x, y)
                            }
                            onActiveTranslationChanged: if (active) { disp.dx = activeTranslation.x; disp.dy = activeTranslation.y }
                        }
                    }
                }
            }
        }
        CfgRow {
            visible: root.outs.length > 1
            label: "Drag a screen to where it stands"
            description: "The one with the blue edge is set up below."
            CfgSegmented {
                options: root.outs.map(o => ({ value: o.name, label: root.called(o) }))
                value: root.sel
                onSelected: function (v) { root.chosen = v }
            }
        }
        CfgRow {
            label: "Recommended scales"
            description: DisplayService.offRecommendation === 0
                ? (root.outs.length > 1 ? "Every screen is on its recommended scale, so apps are the same size on all of them." : "This screen is on its recommended scale.")
                : (DisplayService.offRecommendation === 1 ? "One screen is" : DisplayService.offRecommendation + " screens are") + " on another scale"
                  + (DisplayService.scalesDisagree ? ", so apps look larger on one than on the other." : ".")
            CfgButton {
                label: "Use them"
                enabled: DisplayService.offRecommendation > 0
                onClicked: {
                    DisplayService.stageRecommendedScales()
                    for (const o of root.outs.slice(1)) root.settle(o.name)
                }
            }
        }
    }

    Repeater {
        model: root.outs.length
        delegate: CfgSection {
            id: card
            required property int index
            readonly property var out: root.outs[card.index] || ({ name: "" })
            readonly property bool on: card.out.enabled !== false
            title: root.called(card.out)
            shown: root.sel === card.out.name

            CfgRow {
                label: "Use this screen"
                plainText: true
                description: card.out.description && card.out.description !== card.out.name
                    ? card.out.description.replace(/\s*\([^)]*\)$/, "") + ", " + card.out.name : card.out.name
                disabledReason: card.on && root.outs.filter(o => o.enabled !== false).length === 1
                    ? "The only screen in use cannot be turned off." : ""
                CfgSwitch { checked: card.on; onToggled: function (v) { root.stage(card.out.name, "enabled", v) } }
            }
            CfgRow {
                id: modes
                label: "Resolution"
                shown: card.on
                // One entry for each size, the first (the panel's own) on top.
                readonly property var sizes: {
                    const seen = {}, out = [], all = card.out.modes || []
                    for (let i = 0; i < all.length; i++) {
                        const key = all[i].width + " × " + all[i].height
                        if (!seen[key]) { seen[key] = true; out.push({ value: key, label: key, mode: i }) }
                    }
                    return out
                }
                property bool all: false
                readonly property string now: card.out.mode ? card.out.mode.width + " × " + card.out.mode.height : ""
                readonly property var offered: modes.all ? modes.sizes
                    : modes.sizes.filter((s, i) => i < 6 || s.value === modes.now)
                description: modes.sizes.length > modes.offered.length ? modes.offered.length + " of " + modes.sizes.length + " shown" : modes.sizes.length + " available"
                wide: modes.sizes.length > 3
                CfgSegmented {
                    options: modes.offered
                    value: modes.now
                    onSelected: function (v) {
                        const s = modes.sizes.find(m => m.value === v)
                        if (!s) return
                        DisplayService.stageMode(card.out.name, s.mode)
                        root.settle(card.out.name)
                    }
                }
            }
            CfgRow {
                shown: card.on && modes.sizes.length > 6
                label: "More resolutions"
                CfgButton { label: modes.all ? "Show fewer" : "Show all"; onClicked: modes.all = !modes.all }
            }
            CfgRow {
                label: "Refresh rate"
                description: "What this resolution offers."
                shown: card.on
                CfgSegmented {
                    options: {
                        const cur = card.out.mode, out = [], all = card.out.modes || []
                        for (let i = 0; cur && i < all.length; i++) {
                            if (all[i].width !== cur.width || all[i].height !== cur.height) continue
                            const hz = Number(all[i].refresh), whole = Math.round(hz)
                            const twin = all.some((m, j) => j !== i && m.width === cur.width && m.height === cur.height && Math.round(Number(m.refresh)) === whole)
                            out.push({ value: i, label: whole <= 0 ? "Automatic" : (twin ? hz.toFixed(2) : whole) + " Hz" })
                        }
                        return out
                    }
                    value: DisplayService.currentModeIndex(card.out)
                    onSelected: function (v) { DisplayService.stageMode(card.out.name, v) }
                }
            }
            CfgRow {
                label: "Scale"
                shown: card.on
                description: {
                    const s = Arrange.size(card.out), rec = DisplayService.recommendedScale(card.out)
                    return "Apps see " + s[0] + " × " + s[1] + ". "
                         + (Number(card.out.scale || 1) === rec ? "This is the recommended scale." : rec.toFixed(2) + "× is recommended.")
                }
                CfgSlider {
                    from: 0.5; to: 3; step: 0.05
                    format: v => v.toFixed(2) + "×"
                    value: Number(card.out.scale || 1)
                    onMoved: function (v) { root.stage(card.out.name, "scale", v) }
                }
            }
            CfgRow {
                label: "Rotation"
                shown: card.on
                CfgSegmented {
                    options: DisplayService.transforms
                    value: String(card.out.transform || "normal")
                    onSelected: function (v) { root.stage(card.out.name, "transform", v) }
                }
            }
            CfgRow {
                label: "Variable refresh rate"
                description: "Smoother games on screens that support it."
                shown: card.on
                CfgSwitch { checked: !!card.out.adaptive_sync; onToggled: function (v) { root.stage(card.out.name, "adaptive_sync", v) } }
            }
            CfgRow {
                label: "Position"
                description: "Top left corner in pixels, across and down."
                shown: card.on
                CfgTextField {
                    id: spot
                    fieldWidth: theme.px(120)
                    readonly property string now: Math.round(card.out.x || 0) + ", " + Math.round(card.out.y || 0)
                    text: spot.now
                    placeholder: "0, 0"
                    invalid: !/^\s*-?\d+\s*,\s*-?\d+\s*$/.test(spot.text)
                    onAccepted: function (t) {
                        const m = String(t).match(/^\s*(-?\d+)\s*,\s*(-?\d+)\s*$/)
                        if (m) root.settle(card.out.name, parseInt(m[1], 10), parseInt(m[2], 10))
                        spot.text = Qt.binding(() => spot.now)
                    }
                }
            }
        }
    }

    CfgSection {
        title: "Brightness and night light"
        CfgRow {
            shown: BrightnessService.max > 0
            label: "Brightness"
            description: "The laptop screen."
            CfgSlider {
                from: 1; to: 100; suffix: "%"
                value: Math.round(BrightnessService.value * 100)
                onMoved: function (v) { BrightnessService.setRaw(Math.round(v / 100 * BrightnessService.max)) }
            }
        }
        Repeater {
            model: BrightnessService.ddcMonitors.length
            delegate: CfgRow {
                id: ddc
                required property int index
                readonly property var mon: BrightnessService.ddcMonitors[ddc.index] || ({})
                shown: ddc.mon.value >= 0
                label: "Brightness"
                description: ddc.mon.connector || "The other screen."
                CfgSlider {
                    from: 0; to: 100; suffix: "%"
                    value: Math.round((ddc.mon.value || 0) * 100)
                    onMoved: function (v) { BrightnessService.setDdc(ddc.mon.bus, v / 100) }
                }
            }
        }
        CfgRow {
            label: "Night light"
            description: CompositorService.nightLightError !== "" ? CompositorService.nightLightError : "Warmer colours, easier on the eyes in the evening."
            disabledReason: CompositorService.nightLightSupported ? "" : "This session has no way to warm the screen."
            CfgSwitch { checked: CompositorService.nightLightActive; onToggled: function (v) { CompositorService.setNightLight(v) } }
        }
        CfgRow {
            label: "Warmth"
            description: "Lower is warmer. 6500 K changes nothing."
            disabledReason: CompositorService.nightLightSupported ? "" : "This session has no way to warm the screen."
            CfgSlider {
                from: 1000; to: 6500; step: 100; suffix: " K"
                value: SettingsService.nightLightTemp
                onMoved: function (v) { CompositorService.setNightLightTemperature(v) }
            }
        }
    }

    CfgSection {
        title: "Colour profiles"
        shown: DisplayService.engineCanColour
        Component.onCompleted: DisplayService.refreshColour()

        CfgRow {
            shown: DisplayService.colourError !== "" || DisplayService.colourNotice !== ""
            art: DisplayService.colourError !== "" ? "warn" : "info"
            tone: DisplayService.colourError !== "" ? "warn" : ""
            label: DisplayService.colourError !== "" ? "The profile was not changed" : "The profile is stored"
            plainText: true
            description: DisplayService.colourError !== "" ? DisplayService.colourError : DisplayService.colourNotice
        }
        Repeater {
            model: DisplayService.colourOutputs
            delegate: CfgRow {
                id: tint
                required property var modelData
                label: root.called(tint.modelData)
                plainText: true
                wide: true
                disabledReason: DisplayService.colordAvailable ? "" : "The colour service is not running."
                description: {
                    const hdr = tint.modelData.hdr
                    const p = DisplayService.colourProfiles.find(q => tint.modelData.profile && q.id === tint.modelData.profile.id)
                    const s = p && tint.modelData.support ? tint.modelData.support[p.id] : null
                    const says = !hdr || !hdr.edid ? "The screen does not say what it supports." : hdr.static_metadata ? "Supports HDR." : "Does not support HDR."
                    return says + (tint.modelData.profile && tint.modelData.profile.vcgt === null ? " Its profile cannot be read." : "")
                        + (s && s.supported === false && s.coverage !== null ? " It shows about " + Math.round(s.coverage * 100) + "% of this profile's colours." : "")
                }
                CfgSegmented {
                    visible: DisplayService.colourProfiles.length > 0
                    options: DisplayService.colourProfiles.map(function (p) {
                        const s = (tint.modelData.support || {})[p.id], bad = !!s && s.supported === false
                        return { value: p.id, label: p.title, dimmed: bad,
                                 hint: bad && s.coverage !== null ? "This screen shows about " + Math.round(s.coverage * 100) + "% of these colours" : "" }
                    })
                    value: tint.modelData.profile ? tint.modelData.profile.id : ""
                    onSelected: function (v) { DisplayService.assignProfile(tint.modelData.name, v) }
                }
            }
        }
        CfgRow {
            label: "Colour service"
            description: DisplayService.colordAvailable
                ? DisplayService.colourProfiles.length + (DisplayService.colourProfiles.length === 1 ? " profile" : " profiles") + " installed, "
                  + DisplayService.colourOutputs.filter(o => o.profile).length + " in use."
                : "Profiles cannot be stored or read without it."
            status: DisplayService.colourLoading ? "Reading…" : DisplayService.colordAvailable ? "Running" : "Not running"
            statusTone: DisplayService.colourLoading ? "dim" : DisplayService.colordAvailable ? "ok" : "warn"
        }
        CfgRow {
            shown: DisplayService.curveReason !== ""
            label: "Calibration curve"
            plainText: true
            description: SettingsLook.says(DisplayService.curveReason)
        }
    }
}
