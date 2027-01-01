import QtQuick
import "../../"
import "../../services"
import "settings-semantics.js" as Semantics

// A settings row: label (+ optional description) on the left, a control on the
// right. Put the control as a child — it is placed in the right-hand slot.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    // ── right-to-left (roadmap P2-004) ────────────────────────────────────────
    // RTL in this shell was recorded for nineteen rounds as "the image cannot
    // render it". Round 20 measured that and it is false: Arabic, Hebrew, Thai
    // and Devanagari all fall out of the hardcoded JetBrains Mono into
    // image-owned fonts that cover them. What was actually missing is LAYOUT —
    // zero `LayoutMirroring` and zero `layoutDirection` in the whole tree — so
    // a reader of those scripts got a row whose label sat on the wrong side of
    // the side they read from.
    //
    // The switch is the application's own direction, which Qt takes from the
    // locale. Measured rather than assumed, because the image installs
    // `glibc-langpack-en` only: `Qt.application.layoutDirection` is
    // RightToLeft under LANG=ar_EG.UTF-8 and he_IL.UTF-8 and LeftToRight with
    // LANG unset, because QLocale parses the locale NAME itself instead of
    // asking the C library for a catalogue it does not have.
    //
    // `childrenInherit`, because the row's own anchors are half of it: the
    // control it holds anchors itself inside the row's right-hand slot.
    //
    // What this does NOT reach is recorded by tests/run-rtl-test.sh rather than
    // implied here — mirroring acts on anchors and positioners and cannot touch
    // an explicit `x:`.
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    property string label:       ""
    property string description: ""
    // How many lines the description may use before it is elided. Two keeps a
    // settings list scannable; 0 shows all of it, for a row whose description is
    // the content (an explanation, not a caption), where "…" would cut off the
    // half of the sentence that answers the question.
    property int    descriptionLines: 2
    // A row lights on hover only when it holds a control (UI/UX Phase 17):
    // prose rows — a heading's explanation, a readout — lit up and did nothing.
    property bool   hoverable:   slot.children.length > 0
    // Why the running compositor cannot do this. Non-empty means the control is
    // switched off and the reason is shown in place of the description — the
    // honest alternative to a switch that moves and changes nothing, which is
    // what UI-003 was reported about. The reason is a sentence for a user, not
    // an option name: see rime-input-apply's CAPABILITIES table, which is where
    // these strings come from rather than being written here.
    property string disabledReason: ""
    readonly property bool unavailable: disabledReason !== ""
    // What is actually in effect, shown beside the control rather than in place
    // of it. A control that writes and never reads cannot tell a working
    // setting from one whose backend stopped listening, and a readout the user
    // has to open a terminal to see is not a read-back.
    property string status: ""
    // The readout disagrees with what this page asked for. Coloured rather than
    // worded, because the row already has a label and a description and a third
    // sentence would bury it.
    property bool   statusWarns: false
    // The label, description and readout come from outside the shell (a file
    // root wrote, a daemon's answer) and must be drawn as the characters they
    // are. Off by default: Text's AutoText reads `<b>` as markup, which some
    // callers' own strings rely on.
    property bool   plainText:   false

    // When this particular control reaches the machine, if it is not now. One
    // of settings-semantics.js's EFFECTS: "relogin", "reboot", "apply",
    // "reload". The default "now" renders nothing on purpose — a page that
    // stamps "takes effect immediately" on every row has taught the reader to
    // skip the one line that matters (roadmap P0-023, criterion 1).
    //
    // Distinct from `status`, which is what the machine reports back NOW.
    // `effect` is about a value that has not reached it yet.
    property string effect: ""

    readonly property string _effectNote: Semantics.effectNote(root.effect)

    default property alias control: slot.data

    // ── The new look (SettingsLook) ───────────────────────────────────────────
    // `shown` instead of `visible` for a row that comes and goes: it opens and
    // closes by height there, and shows and hides at once in the classic look.
    // `wide` puts the control under the words; a control too wide for its half
    // of the row goes there by itself. `art` is the icon in the chip in front,
    // `tone` colours the chip, `statusTone` the readout ("ok", "warn", "bad",
    // "blue", "dim"). `lead` is anything else drawn in front: a picture.
    property bool   shown:      true
    property bool   wide:       false
    property string art:        ""
    property string tone:       ""
    property string statusTone: root.statusWarns ? "warn" : ""
    property Component lead:    null
    property real   glowPast:   0      // how much further right the search's light reaches
    // Optional SettingsService key for a subtle per-row "Reset to default" button
    // that appears automatically whenever the setting differs from its default.
    property string resetKey:   ""
    readonly property bool _canReset: root.resetKey !== "" && !SettingsService.isDefault(root.resetKey)
    signal resetClicked()

    property bool _ready: false
    property real _amount: root.shown ? 1 : 0
    Behavior on _amount {
        enabled: root._ready && SettingsLook.on && SettingsLook.settled && Motion.spatial(1000) > 0
        NumberAnimation {
            duration: root.shown ? SettingsLook.foldOpen : SettingsLook.foldClose
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown ? SettingsLook.glide : Motion.standard
        }
    }
    visible: root._amount > 0
    clip:    root._amount < 1
    opacity: SettingsLook.on ? root._amount : 1

    // What the control would like to be, wherever it stands: read from the
    // control, never from the slot, which is as wide as the row once it is under
    // the words.
    readonly property real _controlWidth: {
        if (!SettingsLook.on) return 0
        let w = 0
        for (const c of slot.children)
            if (c.visible) w += c.naturalWidth !== undefined ? c.naturalWidth : c.implicitWidth
        return w
    }
    readonly property bool _stacked: SettingsLook.on && slot.children.length > 0
        && root.width > 0 && (root.wide || root._controlWidth > root.width - chip.width - theme.px(230))
    on_StackedChanged: root._fill()
    // Placed by y, not by anchors: a row changes between the two arrangements
    // while it is alive, and an anchor line cannot replace another in one step.
    function _middle(h) {
        const half = v => Math.floor(v) % 2 ? (v + 1) / 2 : v / 2
        return half(root.height) - half(h)
    }
    function _fill() {
        for (const c of slot.children)
            if (c.naturalWidth !== undefined)
                c.width = root._stacked ? Qt.binding(() => root.width) : undefined
    }

    // Shows where a search landed: the row lights up once and settles.
    function flash() { if (SettingsLook.on) pulse.restart() }

    // ── What a screen reader is told about this row ──────────────────────────
    //
    // The problem this solves is structural, not a missing property. A row's
    // words — the label, the description, the reason it is switched off, the
    // effective value read back from the machine — are sibling Text items. The
    // CONTROL is a separate object with none of them, so a reader that lands on
    // the switch announces an unnamed checkbox and the user is toggling
    // something anonymous. Naming the control at each call site would mean
    // touching 294 rows across eleven pages and would rot the first time
    // somebody changed a label and not its twin.
    //
    // So the row hands its own words to whatever control was put in it. An
    // attached Accessible object is a real QObject property, so it can be
    // written from here — verified, not assumed — and a control that already
    // names itself (CfgButton carries its own label) is left alone.
    //
    // `status` is in the description on purpose: it is what the machine reports
    // is ACTUALLY in effect, and a sighted user reads it beside the control. A
    // reader that omitted it would be missing the one thing distinguishing a
    // setting that worked from one whose backend stopped listening.
    // A row whose CONTENT is the information — a command to copy, a path, a
    // version — loses that information to the adoption above: the content Text
    // has no name of its own, so it is adopted and given the ROW's label, and
    // what it actually says is replaced rather than added to. Measured on the
    // recovery page, where a reader was told "Boot the previous deployment.
    // Run this in a terminal" and never heard `sudo rime rollback`, which is
    // the entire point of that row.
    //
    // Appended to the description rather than overwriting anything, and it
    // renders nothing: this is text for a reader, not a fourth visible line.
    property string a11yExtra: ""

    readonly property string a11yDescription: {
        var parts = []
        if (root.unavailable)             parts.push(root.disabledReason)
        else if (root.description !== "") parts.push(root.description)
        if (root.a11yExtra !== "")        parts.push(root.a11yExtra)
        if (root.status !== "")           parts.push("Currently " + root.status)
        if (root._effectNote !== "")      parts.push(root._effectNote)
        return parts.join(". ")
    }

    // The controls this row supplies accessible text for: the ones that had no
    // name of their own when they were placed. Decided once, so a row cannot
    // start overwriting a control that names itself later.
    property var _adopted: []

    function _adoptControls() {
        var kids = slot.data
        var out  = []
        for (var i = 0; i < kids.length; i++) {
            var c = kids[i]
            // A non-Item child (a Timer, a Connections) has no Accessible
            // attachment worth writing to; `visible` is the cheap Item test
            // that does not itself create an attachment on everything.
            if (!c || c.visible === undefined) continue
            if (c.Accessible.name === "") out.push(c)
        }
        root._adopted = out
        root._pushA11y()
    }

    function _pushA11y() {
        for (var i = 0; i < root._adopted.length; i++) {
            var c = root._adopted[i]
            if (root.label !== "") c.Accessible.name = root.label
            c.Accessible.description = root.a11yDescription
        }
    }

    Component.onCompleted:     { root._adoptControls(); root._fill(); root._ready = true }
    onLabelChanged:            root._pushA11y()
    onA11yDescriptionChanged:  root._pushA11y()
    Connections {
        target: slot
        function onChildrenChanged() { root._adoptControls(); root._fill() }
    }

    width: parent ? parent.width : 0

    // As tall as what it holds, with a floor.
    //
    // This used to be two constants — 56 with a description, 44 without —
    // chosen for how tall two lines are at scale 1.0. The text inside is sized
    // with Theme.fs(), which scales; the row was not, so from 1.5x upward every
    // row with a description drew its second line outside itself. Nothing
    // noticed, because a clipped line is not an error: the row's own rectangle
    // is right, its neighbours are right, and the sentence is simply gone.
    // tests/nav-geometry-test.qml's page block found 34 of them on the first
    // run that graded a page.
    //
    // The control and the readout are in the maximum too: either one taller
    // than the text beside it would have hung out of the bottom the same way.
    readonly property real _classicHeight: Math.max(44, texts.implicitHeight + 14,
                                                    slot.height + 12, readout.height + 12)
    readonly property bool _bare: slot.children.length === 0 && root.description === "" && root.art === ""
    readonly property real _newHeight: root._stacked
        ? theme.px(11) + texts.implicitHeight + theme.px(11) + slot.height + theme.px(15)
        : Math.max(theme.px(root._bare ? 46 : 56), texts.implicitHeight + theme.px(root._bare ? 12 : 22),
                   slot.height + theme.px(root._bare ? 12 : 22), chip.height + theme.px(20))
    implicitHeight: SettingsLook.on ? Math.round(root._newHeight * root._amount) : root._classicHeight
    height:         implicitHeight

    // The row's text sits on the page's one left edge — the page title's, the
    // section labels' (UI/UX Phase 17; it hung 10 px inside them) — and its
    // control on the right edge; the hover layer bleeds 8 px past both, into
    // the room CfgScroll leaves for it.
    Rectangle {
        visible: !SettingsLook.on
        anchors.fill:        parent
        anchors.leftMargin:  -8
        anchors.rightMargin: -8
        radius:       theme.radiusS
        color:        (root.hoverable && hov.hovered) ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.03) : "transparent"
        Behavior on color { MotionColor {} }
    }
    HoverHandler { id: hov; enabled: root.hoverable && !SettingsLook.on }

    // The new look's line between two rows: not above the first of a card.
    Rectangle {
        visible: SettingsLook.on && root.y > 1
        width: parent.width; height: 1
        color: SettingsLook.line
    }
    Rectangle {
        id: glow
        visible: opacity > 0
        opacity: 0
        anchors.fill: parent
        anchors.margins: theme.px(3)
        anchors.leftMargin:  -theme.px(13)
        anchors.rightMargin: -theme.px(13) - root.glowPast
        radius: theme.px(11)
        color: SettingsLook.accent
        SequentialAnimation {
            id: pulse
            NumberAnimation { target: glow; property: "opacity"; from: 0; to: 0.2; duration: SettingsLook.glowIn }
            PauseAnimation  { duration: SettingsLook.glowHold }
            NumberAnimation { target: glow; property: "opacity"; to: 0; duration: SettingsLook.glowOut }
        }
    }

    Item {
        id: chip
        readonly property bool used: SettingsLook.on && (root.art !== "" || root.lead !== null)
        width:  chip.used ? theme.px(36) : 0
        height: width
        anchors.left: parent.left
        y: root._stacked ? theme.px(11) : root._middle(chip.height)
        Loader {
            anchors.fill: parent
            active: chip.used
            sourceComponent: root.lead !== null ? root.lead : chipArt
        }
        Component {
            id: chipArt
            Rectangle {
                radius: theme.px(11)
                // "on" is the filled chip of something that is here now.
                color: root.tone === "on" ? SettingsLook.accent : SettingsLook.wash(root.tone)
                Behavior on color { MotionColor { role: "state" } }
                LookIcon {
                    anchors.centerIn: parent
                    name:  root.art
                    size:  theme.px(18)
                    color: root.tone === "on" ? SettingsLook.accentInk
                         : root.tone === "" ? SettingsLook.dim : SettingsLook.tone(root.tone)
                }
            }
        }
    }

    Column {
        id: texts
        anchors.left:           chip.right
        anchors.leftMargin:     chip.used ? theme.px(14) : 0
        anchors.right:          root._stacked ? parent.right : readout.visible ? readout.left : slot.left
        anchors.rightMargin:    root._stacked ? 0 : SettingsLook.on ? theme.px(24) : 12
        y: root._stacked ? theme.px(11) : root._middle(texts.height)
        spacing: SettingsLook.on ? theme.px(1) : 3

        // Each text sits in a box of whole lines: what a Text says it needs
        // for a fixed line height is a pixel or two more than that. (`height`, not
        // `implicitHeight`: reading that one lays the text out, and the box again.)
        Item {
            width:  parent.width
            height: SettingsLook.on ? theme.px(19) : labelText.height
            Text {
                id: labelText
                width:          resetBtn.visible ? parent.width - resetBtn.width - theme.px(6) : parent.width
                text:           root.label
                textFormat:     root.plainText ? Text.PlainText : Text.AutoText
                font.pixelSize: SettingsLook.on ? theme.fs(13.5) : theme.typeBody
                font.weight:    SettingsLook.on ? Font.DemiBold : Font.Normal
                color:          root.unavailable && !SettingsLook.on ? Theme.textSecondary : Theme.textPrimary
                elide:          Text.ElideRight
                lineHeightMode: SettingsLook.on ? Text.FixedHeight : Text.ProportionalHeight
                lineHeight:     SettingsLook.on ? theme.px(19) : 1
            }
            Rectangle {
                id: resetBtn
                visible: opacity > 0
                opacity: root._canReset && !root.unavailable ? 1 : 0
                width:  theme.px(20)
                height: width
                radius: width / 2
                anchors.left: labelText.left
                anchors.leftMargin: Math.min(labelText.implicitWidth, labelText.width) + theme.px(6)
                anchors.verticalCenter: labelText.verticalCenter
                color: resetArea.containsMouse ? SettingsLook.buttonHover : "transparent"
                Behavior on opacity { MotionFade { role: "hover" } }
                Behavior on color { MotionColor { role: "hover" } }
                Text {
                    anchors.centerIn: parent
                    text: "↺"
                    font.pixelSize: theme.fs(12)
                    font.weight: Font.DemiBold
                    color: resetArea.containsMouse ? Theme.textPrimary : Theme.textSecondary
                    Accessible.ignored: true
                }
                MouseArea {
                    id: resetArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.resetKey !== "") SettingsService.reset(root.resetKey)
                        root.resetClicked()
                    }
                }
                Accessible.role: Accessible.Button
                Accessible.name: "Reset " + root.label + " to default"
            }
        }
        Item {
            width:   parent.width
            height:  SettingsLook.on ? descriptionText.lineCount * theme.px(17) : descriptionText.height
            visible: descriptionText.text !== ""
            Text {
                id: descriptionText
                width:          SettingsLook.on ? Math.min(parent.width, theme.px(540)) : parent.width
                text:           root.unavailable ? root.disabledReason : root.description
                textFormat:     root.plainText ? Text.PlainText : Text.AutoText
                font.pixelSize: SettingsLook.on ? theme.fs(12.5) : theme.typeCaption
                color:          Theme.textSecondary
                lineHeightMode: SettingsLook.on ? Text.FixedHeight : Text.ProportionalHeight
                lineHeight:     SettingsLook.on ? theme.px(17) : 1
                wrapMode:       Text.WordWrap
                maximumLineCount: root.descriptionLines > 0 && !SettingsLook.on ? root.descriptionLines : 1000
                elide:          Text.ElideRight
            }
        }
        Text {
            width:          parent.width
            visible:        root._effectNote !== ""
            text:           SettingsLook.on ? (SettingsLook.whenItCounts[root.effect] || root._effectNote) : root._effectNote
            font.pixelSize: SettingsLook.on ? theme.fs(12.5) : theme.typeCaption
            color:          SettingsLook.on ? SettingsLook.accent : Theme.info
            wrapMode:       Text.WordWrap
            maximumLineCount: 2
            elide:          Text.ElideRight
        }
    }

    Item {
        id: slot
        // `enabled` propagates to children, so one property switches off every
        // MouseArea and HoverHandler inside whatever control the caller put
        // here. A dimmed control that still responds is worse than none.
        enabled:                !root.unavailable
        opacity:                root.unavailable ? (SettingsLook.on ? 0.4 : 0.32) : 1.0
        anchors.right:          parent.right
        y: root._stacked ? root.height - slot.height - theme.px(15) : root._middle(slot.height)
        width:  root._stacked ? root.width : childrenRect.width
        height: childrenRect.height
        Behavior on opacity { MotionFade {} }
    }

    // The effective value. Sits to the LEFT of the control when there is one,
    // so a row can both set and report — which is the whole of "controls read
    // back actual effective state rather than assuming a write succeeded".
    // Hidden while the row is disabled: a reason and a stale readout together
    // say two different things about the same control.
    Text {
        id: readout
        readonly property bool beside: slot.children.length > 0 && !root._stacked
        visible:                root.status !== "" && !root.unavailable
        text:                   root.status
        textFormat:             root.plainText ? Text.PlainText : Text.AutoText
        width:                  SettingsLook.on ? Math.min(implicitWidth, theme.px(360), root.width * 0.55) : implicitWidth
        horizontalAlignment:    SettingsLook.on ? Text.AlignRight : Text.AlignLeft
        wrapMode:               SettingsLook.on ? Text.Wrap : Text.NoWrap
        anchors.right:          readout.beside ? slot.left : parent.right
        anchors.rightMargin:    readout.beside ? (SettingsLook.on ? theme.px(16) : 10) : 0
        y: root._stacked ? theme.px(11) : root._middle(readout.height)
        font.pixelSize:         SettingsLook.on ? theme.fs(13) : theme.typeMono
        font.family:            SettingsLook.on ? Theme.fontUi : Theme.fontMono
        font.weight:            SettingsLook.on ? Font.Medium : Font.Normal
        color:                  SettingsLook.on ? SettingsLook.tone(root.statusTone)
                              : root.statusWarns ? Theme.attention : Theme.textSecondary
    }
}
