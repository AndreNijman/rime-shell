import QtQuick
import Quickshell
import "../../components"
import "../../"

IconBtn {
    id: root

    // ── Rime logo ─────────────────────────────────────
    // Rime OS override (rime-logs 15-rime-logo.md): upstream renders a
    // per-distro nerd-font glyph here. On Rime the brand is Rime regardless of
    // the base, so the button shows the Drift mark (src/components/RimeMark.qml),
    // drawn as vectors: there is no asset to go missing, so no glyph fallback.
    text: ""
    label: "Power menu"
    // The Rime mark is accent-coloured by design (brief §D.3's one exception).
    textColor: Theme.accentText

    // Hover and press. The other bar icons answer by lighting their glyph; this
    // one is an image drawn in the accent, so it had no answer at all (Andre,
    // 2026-09-27: "the rime button … when you hover should show its
    // interactable"). A soft state layer behind the mark — the controls' own
    // 6 % / 10 % — and the mark itself lifts a little.
    Rectangle {
        anchors.centerIn: parent
        width: root.height + theme.px(8)
        height: width
        radius: width / 2
        color: root.stateLayer()
        Behavior on color { MotionColor { role: "hover" } }
    }

    // The Drift mark, vectors, in the live accent (the bar's ink if the accent
    // would vanish into the bar). 11 px wide: a solid mark reads heavier than
    // the spark's open strokes it replaced, and at 11 px it carries the same
    // weight as the bar's glyphs beside it (judged in the bar picture
    // tests/run-rime-mark-test.sh writes with MARK_SHOTS).
    RimeMark {
        id: mark
        objectName: "rimeMark"
        anchors.centerIn: parent
        width: theme.px(11)
        height: Math.round(width * 36.194 / 44)
        accent: root.hovered || root.pressed ? Qt.lighter(Theme.active, 1.25) : Theme.active
        surface: Theme.background
        foreground: root.hovered || root.pressed ? Theme.textPrimary : Theme.text
        Behavior on accent { MotionColor { role: "hover" } }
        Behavior on foreground { MotionColor { role: "hover" } }
    }

    // The open state of the control that opened the power menu (brief §D.5:
    // the same rule on the left notch as on the right).
    OpenPill { shown: Popups.archMenuOpen; glyph: mark }

    onClicked: {
        var next = !Popups.archMenuOpen
        Popups.closeAll()
        Popups.archMenuOpen = next
    }

    BarTooltip {
        target: root
        text: KeybindService.hint("Power menu", "PowerMenu-toggle")
        shown: root.hovered && !root.pressed && !Popups.archMenuOpen
    }
}
