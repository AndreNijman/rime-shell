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
    readonly property bool floats: root.kind === "card" || root.kind === "point"
    readonly property bool side: root.kind === "right" || root.kind === "left"
    readonly property var  def: BarState.key !== "" ? BarState.panels[BarState.key] : null
    readonly property string key: root.here && root.def && root.def.kind === root.kind ? BarState.key : ""
    readonly property alias body: body
    readonly property bool  alive: body.alive
    readonly property alias hold: black
    property BarPanel panel: null         // the one in the body, until it is gone

    property var _made: ({})
    function _make(key) {
        // One instance per file: panels that share one (the network pages) turn
        // into each other in place, and see it by their `key`.
        const file = BarState.panels[key].file, had = root._made[file]
        if (had) { had.key = key; had.title = BarState.panels[key].title; return had }
        const c = Qt.createComponent(Qt.resolvedUrl("panels/" + file))
        if (c.status !== Component.Ready) { console.warn("Rime bar: " + key + ": " + c.errorString()); return null }
        const p = c.createObject(content, { key: key, screenName: root.bar.screenName, visible: false, title: BarState.panels[key].title, bar: root.bar, body: body })
        if (p) root._made[file] = p
        return p
    }

    Binding {
        target: Popups; property: "barSheet"
        when: root.kind === "sheet" && body.open
        value: body.rest.y + body.rest.h
        restoreMode: Binding.RestoreValue
    }

    function _focusPanel(p) { if (p && root.def && root.def.keys !== false) (p.focusItem || p).forceActiveFocus() }
    onKeyChanged: root._turn()
    onReadyChanged: if (root.ready && root.key !== "") root._focusPanel(root.panel)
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
                next.pad = root.kind === "card" ? { top: 18 * root.k, side: 18 * root.k, bottom: 18 * root.k }
                 : root.kind === "point" ? { top: 6 * root.k, side: 6 * root.k, bottom: 6 * root.k }
                 : root.kind === "sheet" ? { top: 14 * root.k, side: 18 * root.k, bottom: 18 * root.k }
                 : { top: (root.hung ? root.bar.style.bar + 10 : 16) * root.k, side: 16 * root.k, bottom: 16 * root.k }
        next.maxHeight = Qt.binding(() => root.outH - (root.side && root.hung ? 24 : root.bar.style.bar + 32) * root.k)
        next.width = Qt.binding(() => Math.max(next.panelWidth, root.side && root.hung ? root.bar.sideWidth(root.kind) : 0))
        body.fromY = BarState.centred ? (root.outH - next.fullHeight) / 2 : BarState.pointer.y
        body.from = root.side ? icon : root.kind !== "point" ? root.outW / 2 : BarState.centred ? (root.outW - next.width) / 2 : BarState.pointer.x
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
        root._focusPanel(next)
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
        // Most of it at once: two texts are hardly ever readable together.
        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel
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
        // Thaw has no plate at rest: a sheet comes out of the edge itself.
        plate: root.kind === "sheet" && !root.bar.style.solid ? Object.assign({}, root.bar.plate, { h: 0 }) : root.bar.plate
        style: root.bar.style
        group: root.kind === "sheet" ? root.bar.group : null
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

    // A card falls from behind the clock's plates: while it does, nothing of it
    // is drawn above their lower edge. The others start at the edge itself.
    Item {
        id: front
        readonly property real from: root.kind === "card" ? root.bar.plate.y + root.bar.plate.h : 0
        y: front.from
        width: root.width; height: root.height - front.from
        clip: root.kind === "card" && body.moving
        Item {
            y: -front.from
            width: root.width; height: root.height

            // What floats stands clear of what is behind it.
            RectangularShadow {
                visible: root.floats && body.path !== ""
                x: body.frame.l; y: body.frame.y
                width: body.frame.r - body.frame.l; height: body.frame.h
                offset.y: 18 * root.k
                blur: 40 * root.k
                radius: 24 * root.k
                color: Qt.rgba(0, 0, 0, 0.6 * Math.min(1, body.frame.h / (160 * root.k)))
            }

            Shape {
                id: shape
                objectName: "barBody"
                anchors.fill: parent
                visible: body.path !== ""
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: Theme.background
                    strokeWidth: root.floats ? 1 : -1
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
                id: black
                x: body.frame.l; y: body.frame.y
                width: body.frame.r - body.frame.l; height: body.frame.h
                enabled: body.open
                acceptedButtons: Qt.AllButtons
            }

            // The panel, revealed by the body. The box is the finished panel's
            // (and the one's that makes way), so its texture keeps its size.
            BarCut {
                id: reveal
                objectName: "barReveal"
                by: shape
                cut: body.alive && (body.moving || !root.ready)
                readonly property var goes: leaving.target
                readonly property real wide: root.panel ? root.panel.width : 0
                // A panel that gets shorter stays whole until the body has shrunk
                // over it: as tall as it has been since the body last stood still.
                readonly property real now: root.panel ? root.panel.fullHeight : 0
                property real most: 0
                readonly property real tall: Math.max(reveal.now, reveal.most)
                onNowChanged: if (reveal.now > reveal.most) reveal.most = reveal.now
                Connections {
                    target: body
                    function onMovingChanged() { if (!body.moving) reveal.most = reveal.now }
                }
                x: Math.floor(reveal.goes ? Math.min(root._x, reveal.goes.x) : root._x)
                y: Math.floor(reveal.goes ? Math.min(root._y, reveal.goes.y) : root._y)
                width:  Math.ceil((reveal.goes ? Math.max(root._x + reveal.wide, reveal.goes.x + reveal.goes.width) : root._x + reveal.wide) - reveal.x)
                height: Math.ceil((reveal.goes ? Math.max(root._y + reveal.tall, reveal.goes.y + reveal.goes.fullHeight) : root._y + reveal.tall) - reveal.y)
                visible: body.alive
                // It fades on the way out only; back to 1 while nothing is there, so
                // that the next one is not faded in (its parts arrive by themselves).
                opacity: body.open || !body.alive || root.panel !== null && root.panel.ownFade ? 1 : 0
                Behavior on opacity { MotionFade { role: "fadeOut" } }
                Item { id: content; x: -reveal.x; y: -reveal.y; width: root.width; height: root.height }
            }
        }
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
                ink: Theme.textPrimary; onLight: !Theme.darkSurface
            }
            BarLeft {
                id: left
                visible: root.kind === "left"
                x: root.bar.leftX
                screenName: root.bar.screenName
                ink: Theme.textPrimary; onLight: !Theme.darkSurface
                room: root.bar.leftRoom
            }
        }
    }
}
