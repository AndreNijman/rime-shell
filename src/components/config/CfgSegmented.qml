import QtQuick
import "../../"
import "../controls"

// Wrapping set of selectable pills. `options` accepts either an array of strings
// or an array of { value, label }. Bind `value`; handle `selected(value)`.
// An option may also carry `dimmed: true` and a `hint`: it is drawn greyed out
// but stays selectable — for a choice that works but is not a good fit, where
// the caller explains why once it is picked.
//
// Each pill is a RimePressable (UI/UX roadmap v3 Phase 16): it dips when
// pressed, hovers as a state layer, rings only for keyboard focus, and draws
// with the palette's roles. The chosen one is surfaceSelected with its label
// in the accent at once. Unlike the tabs, the selection does not travel
// between pills: this is a group that wraps, and a pill sliding across rows
// reads worse than a cross-fade on the state beat.
//
// In the new look (SettingsLook) it is one track of equal columns with a thumb
// that travels, also between rows when there are more choices than fit in one.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    property var options: []
    property var value:   ""
    signal selected(var value)
    // Laid out by hand, once per change, rather than by bindings: the width a
    // pill needs, the width the group gets from its row and the number of
    // columns all hang on each other. The implicit width is always that of one
    // row, so a narrower group was given its width and wraps in it.
    property int  _cellMin: 0
    property int  _cell:    0
    property int  _cols:    1
    property var  _places:  []
    // The width it would like; CfgRow reads it to decide whether to stack.
    property real naturalWidth: 0
    readonly property int  padding: SettingsLook.on ? theme.px(3) : 0
    readonly property real _tick: theme.px(100) + (SettingsLook.on ? 10000 : 0)
    on_TickChanged: root._lay()
    onWidthChanged: root._lay()
    property bool _laying: false
    function _lay() {
        if (root._laying) return
        root._laying = true
        const n = pills.count, at = []
        const words = i => { const it = pills.itemAt(i); return it ? it.words : 0 }
        if (SettingsLook.on) {
            const pad = theme.px(3), tall = theme.px(32)
            let least = theme.px(44)
            for (let i = 0; i < n; i++) least = Math.max(least, Math.ceil(words(i)) + theme.px(30))
            root._cellMin = least
            root.naturalWidth = root.implicitWidth = n * least + 2 * pad
            const room = Math.max(least, Math.floor(root.width - 2 * pad))
            // Closer together before a second row: 8 px each side still parts them.
            const tight = least > theme.px(44) ? least - theme.px(14) : least
            root._cols = n * tight <= room ? Math.max(1, n) : Math.max(1, Math.min(n, Math.floor(room / least)))
            root._cell = Math.floor(room / root._cols)
            for (let i = 0; i < n; i++) at.push({ x: pad + root._cell * (i % root._cols), y: pad + tall * Math.floor(i / root._cols) })
            root._places = at
            root.implicitHeight = n > 0 ? tall * Math.ceil(n / root._cols) + 2 * pad : 0
        } else {
            const gap = 6, tall = 26
            let all = 0
            for (let i = 0; i < n; i++) all += words(i) + 20 + (i > 0 ? gap : 0)
            root.naturalWidth = root.implicitWidth = all
            let x = 0, y = 0
            for (let i = 0; i < n; i++) {
                const w = words(i) + 20
                if (x > 0 && x + w > root.width + 0.01) { x = 0; y += tall + gap }
                at.push({ x: x, y: y })
                x += w + gap
            }
            root._places = at
            root.implicitHeight = n > 0 ? y + tall : 0
        }
        root._laying = false
    }

    // ── Keyboard (UI/UX roadmap v3 Phase 21) ─────────────────────────────────
    // A radio group: ONE Tab stop, landing on the chosen pill; the arrows move
    // between pills (Left/Right in reading order, Up/Down too), Home/End to the
    // ends, and Space/Return choose. Every pill was its own Tab stop — a page
    // of these was a long walk. The arrows move focus and do NOT choose: many
    // pages apply at once (Light or dark and the colour scheme re-run matugen),
    // and arrowing across them must not apply each one on the way.
    property int _focusIdx: -1        // the pill the arrows are on, while inside
    function _valOf(o) { return (o && o.value !== undefined) ? o.value : o }
    readonly property int _activeIdx: {
        for (var i = 0; i < root.options.length; i++)
            if (root._valOf(root.options[i]) === root.value) return i
        return -1
    }
    readonly property int _stop: root._focusIdx >= 0 ? root._focusIdx : Math.max(0, root._activeIdx)
    function _focus(i) {
        const it = pills.itemAt(Math.max(0, Math.min(root.options.length - 1, i)))
        if (it) it.forceActiveFocus()
    }
    // New options rebuild the pills, and a destroyed pill never reports losing
    // focus: a stale index past the end would leave the group no Tab stop.
    onOptionsChanged: root._focusIdx = -1
    function _leftGroup() {
        for (var i = 0; i < pills.count; i++)
            if (pills.itemAt(i) && pills.itemAt(i).activeFocus) return
        root._focusIdx = -1           // re-entering lands on the chosen pill again
    }

    // Under the pills.
    Item {
        Rectangle {
            visible: SettingsLook.on
            width:  root.width
            height: root.height
            radius: theme.px(10)
            color:  SettingsLook.field
        }
        Rectangle {
            id: thumb
            readonly property int at: Math.max(0, root._activeIdx)
            visible: SettingsLook.on && opacity > 0
            opacity: root._activeIdx >= 0 ? 1 : 0
            width:  root._cell
            height: theme.px(32)
            // The column and the row travel, not the pixels: a group that is
            // laid out again keeps its thumb under its label.
            readonly property int col: thumb.at % root._cols
            x: root.padding + root._cell * (Qt.application.layoutDirection === Qt.RightToLeft
                                            ? root._cols - 1 - thumbCol.value : thumbCol.value)
            y: root.padding + theme.px(32) * thumbRow.value
            SpringFollower { id: thumbCol; role: "choice"; epsilon: 0.002; live: thumb.placed; target: thumb.col }
            SpringFollower { id: thumbRow; role: "choice"; epsilon: 0.002; live: thumb.placed; target: Math.floor(thumb.at / root._cols) }
            property bool placed: false
            Timer { interval: 60; running: SettingsLook.on && pills.count > 0; onTriggered: thumb.placed = true }
            radius: theme.px(8)
            color:  SettingsLook.thumb
        }
    }

    Repeater {
        id: pills
        model: root.options
        onCountChanged: root._lay()
        delegate: RimePressable {
            id: pill
            required property var modelData
            required property int index
            activeFocusOnTab: pill.interactive && pill.index === root._stop
            onActiveFocusChanged: {
                if (pill.activeFocus) root._focusIdx = pill.index
                else Qt.callLater(root._leftGroup)
            }
            // Left/Right follow the reading direction: in a mirrored row the
            // pill to the left is the next one. Read from the application's
            // direction, which is what CfgScroll mirrors every page from.
            readonly property int _ahead: Qt.application.layoutDirection === Qt.RightToLeft ? -1 : 1
            Keys.onLeftPressed:  function (e) { root._focus(pill.index - pill._ahead); e.accepted = true }
            Keys.onRightPressed: function (e) { root._focus(pill.index + pill._ahead); e.accepted = true }
            Keys.onUpPressed:    function (e) { root._focus(pill.index - 1); e.accepted = true }
            Keys.onDownPressed:  function (e) { root._focus(pill.index + 1); e.accepted = true }
            Keys.onPressed: function (e) {
                if (e.key === Qt.Key_Home)     { root._focus(0); e.accepted = true }
                else if (e.key === Qt.Key_End) { root._focus(root.options.length - 1); e.accepted = true }
            }
            readonly property var    _val: (modelData && modelData.value !== undefined) ? modelData.value : modelData
            readonly property string _lbl: (modelData && modelData.label !== undefined) ? modelData.label : modelData
            readonly property bool   active: root.value === _val
            readonly property bool   dimmed: !!(modelData && modelData.dimmed)
            readonly property string _hint: (modelData && modelData.hint) ? modelData.hint : ""

            // Each pill is its own control: it has its own words, its own
            // selected state, and a keyboard user has to be able to reach and
            // choose each one (through the arrows, above). The group's meaning ("Scaling mode") comes from
            // the CfgRow around it; what a pill must say for itself is which
            // option it is and whether it is the chosen one.
            objectName: "cfgSegmentedPill"
            Accessible.role:      Accessible.RadioButton
            Accessible.checkable: true
            Accessible.checked:   pill.active
            Accessible.name:      String(pill._lbl)
            Accessible.description: pill._hint
            function choose() { root.selected(pill._val) }
            onActivated: pill.choose()

            readonly property real words: t.implicitWidth
            onWordsChanged: root._lay()
            Component.onCompleted: root._lay()
            readonly property var _place: root._places[pill.index] || ({ x: 0, y: 0 })
            x: pill._ahead > 0 ? pill._place.x : root.width - pill._place.x - pill.width
            y: pill._place.y
            height: SettingsLook.on ? theme.px(32) : 26
            width:  SettingsLook.on ? root._cell : pill.words + 20
            radius: SettingsLook.on ? theme.px(8) : theme.radiusS
            pressedScale: SettingsLook.on ? 1 : Motion.pressScale
            Rectangle {
                visible: !SettingsLook.on
                anchors.fill: parent
                radius: pill.radius
                opacity: pill.dimmed ? (pill.active ? 0.7 : 0.4) : 1.0
                color: pill.tint(pill.active ? Theme.surfaceSelected : Theme.surfaceRaised)
                border.width: 1
                border.color: pill.active
                    ? Qt.rgba(Theme.accentText.r, Theme.accentText.g, Theme.accentText.b, 0.42)
                    : Theme.outlineSoft
                Behavior on color        { MotionColor { role: "state" } }
                Behavior on border.color { MotionColor { role: "state" } }
            }

            Text {
                id: t
                anchors.centerIn: parent
                text:           pill._lbl
                font.pixelSize: SettingsLook.on ? theme.fs(13) : theme.fs(11)
                font.weight:    SettingsLook.on ? Font.DemiBold : pill.active ? Font.Medium : Font.Normal
                // At once, so the choice reads before anything else moves.
                color:          SettingsLook.on ? (pill.active || pill.hovered ? Theme.textPrimary : Theme.textSecondary)
                              : pill.active ? Theme.accentText : Theme.textSecondary
                opacity:        pill.dimmed ? (pill.active ? 0.7 : 0.55) : 1.0
            }
            RimeFocusRing { target: pill; anchors.margins: SettingsLook.on ? -1 : -4 }
        }
    }
}
