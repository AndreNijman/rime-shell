import QtQuick
import "../../"

// Single-line editable field. Bind `text`; handle `edited` (per keystroke) and
// `accepted` (Enter).
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    property alias  text: input.text
    property string placeholder: ""

    // CfgRow writes the row's label onto the control it was given, which is
    // this Item — but the object a reader lands on is the TextInput inside it,
    // and an accessible name on a wrapper the focus never reaches helps nobody.
    // So the inner field BINDS to the outer name (see input.Accessible.name
    // below) and this wrapper deliberately declares no role of its own, so the
    // reader is not offered two overlapping editable texts.
    //
    // The forwarding is a binding rather than an `onAccessibleNameChanged`
    // handler: attached properties have no such handler, and QML accepts the
    // line at lint time and then fails to build the component at runtime with
    // "Cannot assign to non-existent property". tests/run-a11y-controls-test.sh
    // caught exactly that.
    property int    fieldWidth: SettingsLook.on ? theme.px(220) : 210
    // The new look: what is typed cannot be used, `art` draws an icon in front
    // and `plain` drops the monospace, for a search field.
    property bool   invalid: false
    property string art:     ""
    property bool   plain:   false
    property alias  input:   input
    signal edited(string text)
    signal accepted(string text)

    implicitWidth:  fieldWidth
    implicitHeight: SettingsLook.on ? theme.px(32) : 28
    width:  implicitWidth
    height: implicitHeight

    Rectangle {
        anchors.fill: parent
        // Brief §E "Text field": the high surface with a soft outline, the
        // strong one under the pointer, and the accent while focused — the
        // field IS the focus mark, so no ring.
        radius: SettingsLook.on ? theme.px(root.art !== "" ? 12 : 9) : theme.radiusS
        color:  !SettingsLook.on ? Theme.surfaceHigh : root.art !== "" ? SettingsLook.card : SettingsLook.field
        border.width: SettingsLook.on && input.activeFocus ? 2 : 1
        border.color: SettingsLook.on && root.invalid ? Theme.danger
                    : SettingsLook.on && root.art !== "" && !input.activeFocus ? "transparent"
                    : input.activeFocus ? Theme.accentText
                    : fieldHover.hovered ? Theme.outlineStrong : Theme.outlineSoft
        Behavior on border.color { MotionColor { role: "state" } }
    }
    HoverHandler { id: fieldHover; cursorShape: Qt.IBeamCursor }
    LookIcon {
        id: glass
        visible: SettingsLook.on && root.art !== ""
        name: root.art
        size: theme.px(16)
        color: SettingsLook.dim
        anchors { left: parent.left; leftMargin: theme.px(13); verticalCenter: parent.verticalCenter }
    }
    TextInput {
        id: input
        objectName:          "cfgTextFieldInput"
        anchors.fill:        parent
        anchors.leftMargin:  glass.visible ? theme.px(41) : SettingsLook.on ? theme.px(11) : 10
        anchors.rightMargin: 10
        verticalAlignment:   TextInput.AlignVCenter
        font.pixelSize:      !SettingsLook.on ? theme.fs(11) : root.plain ? theme.fs(13.5) : theme.fs(12)
        font.family:         root.plain ? Theme.fontUi : Theme.fontMono
        color:               Theme.textPrimary
        clip:                true
        selectByMouse:       true
        selectionColor:      Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.4)

        // TextInput does not take Tab focus by default, so this field was
        // mouse-only: a keyboard user could not reach it to type in it at all.
        // The placeholder is a sibling Text that disappears on the first
        // keystroke, so it is not a label — the name comes from the CfgRow.
        activeFocusOnTab:    true
        Accessible.role:     Accessible.EditableText
        Accessible.name:     root.Accessible.name
        Accessible.description: root.placeholder
        onTextEdited: root.edited(text)
        onAccepted:   root.accepted(text)

        Text {
            anchors.fill:       parent
            verticalAlignment:  Text.AlignVCenter
            visible:            input.text === "" && !input.activeFocus
            text:               root.placeholder
            font:               input.font
            color:              Theme.textTertiary
            elide:              Text.ElideRight
        }
    }
}
