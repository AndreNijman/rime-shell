import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets
import "../../"
import "../../services"
import "../controls"
import "../../bar/plates.js" as Plates

// The four top bars as small drawn screens (Settings → Appearance → Top bar).
// Drift comes first and the legacy bar last. The new three are drawn by the bar's own geometry (bar/plates.js), so a
// preview cannot say something the bar does not do. Handle `selected(value)`.
//
// A radio group like CfgSegmented: one Tab stop on the chosen card, the arrows
// move between cards and do not choose, Space and Return do.
Row {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }

    property string value: "drift"
    signal selected(string value)
    spacing: theme.px(SettingsLook.on ? 12 : 10)
    topPadding: SettingsLook.on ? theme.px(16) : 0
    // For CfgRow: it takes the whole row.
    readonly property int naturalWidth: theme.px(780)

    readonly property var options: [
        { value: "drift",   label: "Drift",   note: "Rime's look" },
        { value: "floe",    label: "Floe",    note: "Experimental" },
        { value: "thaw",    label: "Thaw",    note: "Experimental" },
        { value: "classic", label: "Classic", note: "Legacy" }
    ]
    readonly property int _active: Math.max(0, root.options.findIndex(o => o.value === root.value))
    property int _focusIdx: -1
    function _focus(i) {
        const it = cards.itemAt(Math.max(0, Math.min(root.options.length - 1, i)))
        if (it) it.forceActiveFocus()
    }
    function _left() {
        for (let i = 0; i < cards.count; i++) if (cards.itemAt(i) && cards.itemAt(i).activeFocus) return
        root._focusIdx = -1
    }

    Repeater {
        id: cards
        model: root.options
        delegate: RimePressable {
            id: card
            required property var modelData
            required property int index
            readonly property bool chosen: card.index === root._active
            readonly property bool fresh:  card.modelData.value !== "classic"
            readonly property int  _ahead: Qt.application.layoutDirection === Qt.RightToLeft ? -1 : 1

            objectName: "barStyleCard"
            width: Math.floor((root.width - root.spacing * (root.options.length - 1)) / root.options.length)
            height: screenArea.height + words.implicitHeight + root.theme.px(SettingsLook.on ? 10 : 24)
            radius: root.theme.radiusM

            activeFocusOnTab: card.index === (root._focusIdx >= 0 ? root._focusIdx : root._active)
            onActiveFocusChanged: {
                if (card.activeFocus) root._focusIdx = card.index
                else Qt.callLater(root._left)
            }
            Keys.onLeftPressed:  function (e) { root._focus(card.index - card._ahead); e.accepted = true }
            Keys.onRightPressed: function (e) { root._focus(card.index + card._ahead); e.accepted = true }
            Accessible.role:      Accessible.RadioButton
            Accessible.checkable: true
            Accessible.checked:   card.chosen
            Accessible.name:      card.modelData.label + ", " + card.modelData.note
            onActivated: root.selected(card.modelData.value)

            // The new look: the desktop as it is, with the bar on it, and the
            // ring round the one in use.
            ClippingRectangle {
                id: frame
                visible: SettingsLook.on
                width: card.width
                height: root.theme.px(108)
                radius: root.theme.px(11)
                color: SettingsLook.chip
                Image {
                    anchors.fill: parent
                    source: SettingsLook.on && WallpaperService.currentWall !== "" ? "file://" + WallpaperService.currentWall : ""
                    sourceSize.width: 400
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                Rectangle {
                    visible: card.fresh
                    width: parent.width; height: root.theme.px(26)
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.alpha(Theme.fixedDark, 0.55) }
                        GradientStop { position: 1; color: "transparent" }
                    }
                }
            }
            LookRing { target: frame; on: card.chosen }

            Rectangle {
                visible: !SettingsLook.on
                anchors.fill: parent
                radius: card.radius
                color: card.tint(card.chosen ? Theme.surfaceSelected : Theme.surfaceRaised)
                border.width: card.chosen ? 2 : 0
                border.color: Theme.accentText
                Behavior on color { MotionColor { role: "state" } }
            }

            // A corner of a desktop: the bar at 40 % over a quiet picture.
            Rectangle {
                id: screenArea
                parent: SettingsLook.on ? frame.contentItem : card
                x: SettingsLook.on ? 0 : root.theme.px(8); y: x
                width: card.width - 2 * x
                height: SettingsLook.on ? frame.height : root.theme.px(54)
                radius: SettingsLook.on ? 0 : root.theme.px(6)
                clip: true
                color: "transparent"
                gradient: SettingsLook.on ? null : quiet
                Gradient {
                    id: quiet
                    GradientStop { position: 0; color: Qt.darker(Theme.active, 1.5) }
                    GradientStop { position: 1; color: Qt.darker(Theme.active, 2.4) }
                }

                readonly property real k: 0.4 * root.theme.scale
                readonly property var  s: Plates.style(card.modelData.value, SettingsService.barShape)
                readonly property real clockW: (34 + 2 * s.clockPad) * k
                readonly property var  g: Plates.layout(s, width / 2, clockW, Plates.room(s, 24 * k, k), Plates.room(s, 14 * k, k), k)

                // Classic: three notches and the frame, in the palette's own colour.
                Item {
                    anchors.fill: parent
                    visible: !card.fresh
                    Rectangle { anchors.fill: parent; color: "transparent"; radius: parent.parent.radius
                                border.width: 6 * screenArea.k; border.color: Theme.background }
                    Repeater {
                        model: [0, 1, 2]
                        delegate: Rectangle {
                            required property int modelData
                            width: screenArea.width * (modelData === 1 ? 0.34 : 0.24)
                            height: 34 * screenArea.k
                            radius: 10 * screenArea.k
                            y: -radius / 2
                            x: modelData === 0 ? -radius / 2 : modelData === 1 ? (screenArea.width - width) / 2
                                                             : screenArea.width - width + radius / 2
                            color: Theme.background
                        }
                    }
                }

                Shape {
                    anchors.fill: parent
                    visible: card.fresh && screenArea.s.solid
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillColor: Theme.fixedBlack
                        PathSvg { path: card.fresh ? Plates.group(screenArea.s, screenArea.g, screenArea.k) : "" }
                    }
                }

                // What stands in it: an activity, the clock, another activity,
                // and the two sides, as marks rather than words.
                component Mark: Rectangle {
                    property real at: 0
                    x: at - width / 2
                    y: (screenArea.s.y + screenArea.s.h / 2) * screenArea.k - height / 2
                    height: Math.max(2, 5 * screenArea.k); radius: height / 2
                    color: Theme.fixedLight
                }
                Mark { visible: card.fresh; width: 24 * screenArea.k; color: Theme.active
                       at: (screenArea.g.x0 + screenArea.g.x1 - screenArea.s.gap * screenArea.k) / 2 }
                Mark { width: 30 * screenArea.k; at: card.fresh ? (screenArea.g.x1 + screenArea.g.x2) / 2 : screenArea.width / 2 }
                Mark { visible: card.fresh; width: height; color: Theme.danger
                       at: (screenArea.g.x2 + screenArea.g.x3 + screenArea.s.gap * screenArea.k) / 2 }
                Mark { width: 26 * screenArea.k; at: 24 * screenArea.k }
                Mark { width: 26 * screenArea.k; at: screenArea.width - 24 * screenArea.k }
            }

            Column {
                id: words
                x: SettingsLook.on ? 0 : root.theme.px(10)
                y: (SettingsLook.on ? frame.height : root.theme.px(62)) + root.theme.px(SettingsLook.on ? 10 : 7)
                Text {
                    text: card.modelData.label
                    font.family: Theme.fontUi
                    font.pixelSize: root.theme.typeBodyStrong
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                }
                Text {
                    text: card.modelData.note
                    font.family: Theme.fontUi
                    font.pixelSize: SettingsLook.on ? root.theme.fs(12.5) : root.theme.typeCaption
                    color: Theme.textSecondary
                }
            }
            RimeFocusRing { target: card }
        }
    }
}
