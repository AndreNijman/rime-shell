import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../"
import "state"

// One place panels of one kind open in (right, left, card, point, sheet): the
// black body, the panel in it, and, where the body covers the bar's icons, the
// same icons in white on exactly the same pixels, cut to the black.
Item {
    id: root
    required property string kind
    required property var    bar          // BarWindow
    required property bool   here         // this output is the one in use
    required property bool   ready        // the window has a frame on screen
    anchors.fill: parent

    readonly property real k: root.bar.theme.scale
    // The output's size, not the window's: parked, that is one pixel.
    readonly property real outW: root.bar.width
    readonly property real outH: root.bar.screen ? root.bar.screen.height : 1
    readonly property bool hung: root.bar.style.y === 0          // Drift and Thaw; Floe floats
    readonly property bool side: root.kind === "right" || root.kind === "left"
    readonly property var  def: BarState.key !== "" ? BarState.panels[BarState.key] : null
    readonly property string key: root.here && root.def && root.def.kind === root.kind ? BarState.key : ""
    readonly property alias body: body
    readonly property bool  alive: body.alive
    property BarPanel panel: null         // the one in the body, until it is gone

    property var _made: ({})
    function _make(key) {
        // One instance per file: panels that share one (the network pages) turn
        // into each other in place, and see it by their `key`.
        const file = BarState.panels[key].file, had = root._made[file]
        if (had) { had.key = key; had.title = BarState.panels[key].title; return had }
        const c = Qt.createComponent(Qt.resolvedUrl("panels/" + file))
        if (c.status !== Component.Ready) { console.warn("Rime bar: " + key + ": " + c.errorString()); return null }
        const p = c.createObject(content, { key: key, screenName: root.bar.screenName, visible: false, title: BarState.panels[key].title })
        if (p) root._made[file] = p
        return p
    }

    onKeyChanged: root._turn()
    Component.onCompleted: root._turn()
    function _turn() {
        if (root.key === "") {
            if (root.panel) root.panel.shown = false
            body.open = false
            return
        }
        const next = root._make(root.key), last = root.panel
        if (!next) { Popups.closeAll(); return }
        const live = body.alive, icon = root.bar.iconX(root.def.button, root.kind)
        body.fromY = root.bar.pointer.y
        body.from = root.kind === "point" ? root.bar.pointer.x : root.side ? icon : root.outW / 2
        next.pad = root.kind === "card" ? { top: 18 * root.k, side: 18 * root.k, bottom: 18 * root.k }
                 : root.kind === "point" ? { top: 6 * root.k, side: 6 * root.k, bottom: 6 * root.k }
                 : root.kind === "sheet" ? { top: 14 * root.k, side: 18 * root.k, bottom: 18 * root.k }
                 : { top: (root.hung ? 46 : 16) * root.k, side: 16 * root.k, bottom: 16 * root.k }
        next.maxHeight = Qt.binding(() => root.outH - (root.side && root.hung ? 24 : 68) * root.k)
        next.width = Qt.binding(() => Math.max(next.panelWidth, root.side && root.hung ? root.bar.sideWidth(root.kind) : 0))
        if (next !== last || !live) {
            if (last && last !== next) root._leave(last, live)
            root.panel = next
            leaving.release(next)
            next.x = Qt.binding(() => root._x)
            next.y = Qt.binding(() => root._y)
            next.opacity = 1
            next.visible = true
            next.entry = live ? { ox: -1, dx: root._order(last) * 26, dy: 0, wait: 0.02 }
                              : { ox: root.side ? icon / root.k - body.rest.x / root.k : -1, dx: 0, dy: -14, wait: root.kind === "card" ? 0.1 : 0.035 }
            next.clock = Motion.spring("plate").response > 0 ? 0 : 100
            next.opened()
            next.arriving()
        }
        next.shown = true
        body.open = true
        ;(next.focusItem || next).forceActiveFocus()
    }
    // Which way the parts slide between two panels of one side.
    function _order(last) {
        if (!last) return 0
        return root.bar.iconX(root.def.button, root.kind) < root.bar.iconX(BarState.panels[last.key].button, root.kind) ? -1 : 1
    }
    readonly property real _x: root.side || root.kind === "point" ? body.rest.x : (body.frame.l + body.frame.r - (root.panel ? root.panel.width : 0)) / 2
    readonly property real _y: root.side ? body.rest.y : body.frame.y

    // The one that makes way fades where it stands.
    function _leave(p, live) {
        p.shown = false
        if (!live) { p.visible = false; return }
        p.x = p.x; p.y = p.y
        leaving.take(p)
    }
    NumberAnimation {
        id: leaving
        property: "opacity"; to: 0
        duration: Motion.fadeOut
        function take(p) { leaving.finishNow(); leaving.target = p; leaving.start() }
        function release(p) { if (leaving.target === p) { leaving.stop(); leaving.target = null } }
        function finishNow() { if (leaving.target) { leaving.stop(); leaving._gone() } }
        function _gone() { const p = leaving.target; leaving.target = null; if (p && p !== root.panel) { p.visible = false; p.closed() } }
        onFinished: leaving._gone()
    }

    // The parts' own clock, while they arrive.
    FrameAnimation {
        running: root.panel !== null && root.panel.clock < 90 && root.ready && body.open
        onTriggered: {
            const c = root.panel.clock + Math.min(0.05, frameTime) / Math.max(0.05, Motion.spring("plate").response / 0.33)
            root.panel.clock = c > 0.9 ? 100 : c
        }
    }

    BarBody {
        id: body
        kind: root.kind
        edge: root.hung
        k: root.k
        outW: root.outW; outH: root.outH
        plate: root.bar.plate
        w: root.panel ? root.panel.width : 0
        h: root.panel ? root.panel.fullHeight : 0
        ready: root.ready
        onClosed: {
            const p = root.panel
            leaving.finishNow()
            root.panel = null
            if (p) { p.visible = false; p.clock = 100; p.closed() }
        }
    }

    Shape {
        id: shape
        objectName: "barBody"
        anchors.fill: parent
        visible: body.path !== ""
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Theme.background
            strokeWidth: root.kind === "card" || root.kind === "point" ? 1 : -1
            strokeColor: Theme.surfaceSelected
            PathSvg { path: body.path }
        }
        // A path of its own: overlapping in one, the two would cancel out.
        ShapePath {
            fillColor: Theme.background
            strokeWidth: -1
            PathSvg { path: body.more }
        }
    }

    // The black keeps its own clicks.
    MouseArea {
        x: body.frame.l; y: body.frame.y
        width: body.frame.r - body.frame.l; height: body.frame.h
        enabled: body.open
        acceptedButtons: Qt.AllButtons
    }

    // The panel, revealed by the body. It stands at its finished place; a card
    // carries it along.
    Item {
        id: reveal
        // In from the round corners, so a part never stands out past one.
        readonly property real round: Math.min((24 + 26 * Math.min(1, Math.abs(body.frame.dh) / (2400 * root.k))) * root.k, body.frame.h / 2) * 0.3
        readonly property bool flushLeft: root.side && root.hung && root.kind === "left"
        readonly property bool flushRight: root.side && root.hung && root.kind === "right"
        readonly property real inset: root.kind === "point" ? 0 : Math.min(reveal.round, 14 * root.k)
        x: Math.max(0, body.frame.l + (reveal.flushLeft ? 0 : reveal.inset)); y: body.frame.y + (root.side && root.hung ? 0 : reveal.inset)
        width: Math.max(0, Math.min(root.width, body.frame.r - (reveal.flushRight ? 0 : reveal.inset)) - x)
        height: Math.max(0, body.frame.y + body.frame.h - reveal.inset - y)
        clip: true
        visible: body.alive
        opacity: body.open ? 1 : 0
        Behavior on opacity { MotionFade { role: "fadeOut" } }
        Item { id: content; x: -reveal.x; y: -reveal.y; width: root.width; height: root.height }
    }

    // The icons again, white, where the body lies over them.
    Loader {
        active: root.side && root.hung && body.alive
        width: parent.width; height: root.bar.barHeight
        sourceComponent: Item {
            id: strip
            readonly property Item copy: root.kind === "right" ? right : left
            readonly property bool covered: body.frame.h > height + 20 * root.k
                && (root.kind === "right" ? body.frame.l < strip.copy.x - 1 : body.frame.r > strip.copy.x + strip.copy.width + 1)
            layer.enabled: !strip.covered
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                maskEnabled: true
                maskThresholdMin: 0.5; maskSpreadAtMin: 1
                maskSource: cut
            }
            ShaderEffectSource {
                id: cut
                parent: root
                width: strip.width; height: strip.height
                sourceItem: strip.covered ? null : shape
                sourceRect: Qt.rect(0, 0, strip.width, strip.height)
                visible: false
            }
            BarRight {
                id: right
                visible: root.kind === "right"
                x: root.bar.rightX
                screenName: root.bar.screenName
                ink: Theme.textPrimary; onLight: false
            }
            BarLeft {
                id: left
                visible: root.kind === "left"
                x: root.bar.leftX
                screenName: root.bar.screenName
                ink: Theme.textPrimary; onLight: false
                room: root.bar.leftRoom
            }
        }
    }
}
