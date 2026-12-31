import QtQuick
import QtQuick.Effects
import "../"

// One part of a panel. When the panel opens the parts arrive from the pressed
// icon outwards, top to bottom: up from a little above, slightly blurred.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    readonly property real k: root.theme.scale

    property var  _panel: null
    property real _wait: 0
    // 0..1, over 0.44 s at the usual speed.
    readonly property real _p: root._panel && root._panel.clock < 90 ? Math.max(0, Math.min(1, (root._panel.clock - root._wait) / 0.44)) : 1
    readonly property real _e: { const q = root._p - 1; return 1 + 1.35 * q * q * q + 0.35 * q * q }
    readonly property bool _late: root._p < 1

    Component.onCompleted: {
        let p = root.parent
        while (p && !p.isBarPanel) p = p.parent
        root._panel = p
        root._place()
    }
    function _place() {
        const p = root._panel
        if (!p || p.clock > 90) return
        const at = root.mapToItem(p, root.width / 2, 0), e = p.entry
        const far = e.ox < 0 ? 0 : Math.abs(at.x / root.k - e.ox) * 0.00008
        root._wait = e.wait + Math.min(0.17, Math.max(0, at.y / root.k) * 0.00034) + far
    }
    Connections { target: root._panel; function onArriving() { root._place() } }

    // Sharp and clear well before it has arrived.
    readonly property real _clear: Math.min(1, root._e / 0.45)
    opacity: root._clear
    layer.enabled: root._late && root._p > 0 && root._clear < 1
    layer.effect: MultiEffect {
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 8
        blur: (1 - root._clear) * 0.6
    }
    transform: [
        Scale {
            origin.x: root.width / 2; origin.y: root.height / 2
            xScale: 0.965 + 0.035 * root._e; yScale: xScale
        },
        Translate {
            x: root._late && root._panel ? (1 - root._e) * root._panel.entry.dx * root.k : 0
            y: root._late && root._panel ? (1 - root._e) * root._panel.entry.dy * root.k : 0
        }
    ]
}
