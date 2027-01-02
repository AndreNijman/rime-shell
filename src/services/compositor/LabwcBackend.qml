import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.WindowManager
import "../../"
import "boxes.js" as Boxes

// ─── LabwcBackend ─────────────────────────────────────────────────────────────
// CompositorService's labwc adapter: the labwc session.
//
// labwc has no IPC socket and never will: that is a design decision upstream,
// not a gap. It is controllable only through Wayland protocols, so this backend
// is built entirely out of them:
//
//   ext-workspace-v1                    workspaces (list, active, activate)
//   wlr-foreign-toplevel-management      windows (list, activate, close)
//   wlr-output-management (wlr-randr)    output boxes
//
// That is more capability than "no IPC" suggests and less than Hyprland's. The
// honest shape is a capability map with real trues in it, which is exactly why
// consumers ask `can.windowMove` rather than `isLabwc` — half of what they used
// to skip on labwc actually works.
//
// ── Identity is the list position ────────────────────────────────────────────
// labwc leaves ext-workspace's id empty, so there is nothing stable to key on.
// The index into `workspaces` is the identity, and it is what focusWorkspace()
// takes. This is the one backend where a workspace ref is positional, which is
// why callers must take refs from CompositorService.workspaces rather than
// making them up.
// ──────────────────────────────────────────────────────────────────────────────

QtObject {
    id: root

    // The windowset list populates a moment after startup rather than at
    // construction, so readiness is "there is something to show".
    readonly property bool ready: WindowManager.windowsets !== null

    readonly property string displayName: "labwc"

    // labwc has no IPC socket, but it does have a `--version` flag:
    // "labwc 0.9.6 (+xwayland +nls +rsvg +libsfdo)". The About panel used to
    // print "WM: labwc:wlroots" here, straight out of XDG_CURRENT_DESKTOP,
    // because nothing knew how to ask.
    readonly property var versionCommand: ["labwc", "--version"]

    signal focusMoved()

    // labwc publishes no event stream at all, so focus is inferred from the two
    // protocols it does implement: foreign-toplevel for the active window and
    // ext-workspace for the active desktop.
    property Connections _toplevelFocus: Connections {
        target: ToplevelManager
        function onActiveToplevelChanged() { root.focusMoved() }
    }

    onFocusedWorkspaceIdChanged: {
        // The workspace list can arrive after the first window has the focus.
        if (root._focusedNow && root._focusedNow.ws === -1) root._focusedNow.ws = root.focusedWorkspaceId
        if (root._lastFocused.some(e => e.ws === -1))
            root._lastFocused = root._lastFocused.map(e => e.ws === -1 ? Object.assign({}, e, { ws: root.focusedWorkspaceId }) : e)
        root.focusMoved()
    }

    readonly property var capabilities: ({
        workspaces:           true,
        workspaceSwitch:      true,
        specialWorkspace:     false,
        windows:              true,
        // foreign-toplevel reports title and app id but no geometry.
        windowGeometry:       false,
        outputGeometry:       true,
        windowFocus:          true,
        // ext-workspace can activate a workspace and foreign-toplevel can
        // activate a window, but no protocol moves a window between workspaces.
        windowMove:           false,
        windowClose:          true,
        windowPlaces:         false,
        windowPreview:        false,
        overview:             false,
        // The border colour lives in themerc-override, which matugen generates
        // from the wallpaper. There is no live keyword equivalent, and having
        // two writers for one file is how the generated one wins at random.
        accentBorder:         false,
        gaps:                 false,
        tilingLayout:         false,
        keyboardInterception: false,
        // No shader hook: labwc composites through wlroots' scene graph with no
        // hook for a post-processing pass.
        screenShader:         false,
        // wlsunset would work here through wlr-gamma-control, which labwc does
        // implement, but Rime does not ship it. See NiriBackend for the same
        // note — one `true` when it does.
        nightLight:           true,
        keyboardLayouts:     false,
        motion:               false,
        launchEvent:          false,
        shellWindows:         false,
        // rime-os's rime-labwc-keybinds writes rc.xml from an allowlist, so an action it does not know is not delivered.
        shellKeybinds:        false
    })

    // Both feeds are protocol objects the compositor pushes. Nothing polls, so
    // demand is accepted and ignored.
    property bool windowsWanted: false
    property bool titleWanted:   false
    property bool layoutWanted:  false

    // Both false: `windows` and `focusedTitle` are bindings onto
    // foreign-toplevel, which labwc pushes. There is nothing to start and
    // nothing to stop, so releasing a ref does not empty them the way it does
    // on Hyprland. The facade suite asserts that difference rather than
    // assuming Hyprland's refcount semantics are universal.
    readonly property bool windowsPolled: false
    readonly property bool titlePolled:   false

    // ── Workspaces ────────────────────────────────────────────────────────────
    readonly property var workspaces: {
        const out = []
        const src = WindowManager.windowsets || []
        for (let i = 0; i < src.length; i++) {
            const w = src[i]
            out.push({
                id:        i,                    // positional; see the header
                idx:       i,
                ref:       i,
                occupied:  true,
                name:      (w && w.name) ? w.name : String(i + 1),
                output:    "",
                isActive:  !!(w && w.active),
                isFocused: !!(w && w.active),
                isUrgent:  false
            })
        }
        return out
    }

    // rc.xml fixes the desktop count, but ext-workspace advertises exactly those
    // desktops, so the list is already complete and no slots need synthesising.
    readonly property int  workspaceSlots:       0
    readonly property bool specialWorkspaceOpen: false

    readonly property int focusedWorkspaceId: {
        const ws = root.workspaces
        for (let i = 0; i < ws.length; i++)
            if (ws[i].isActive) return ws[i].id
        return -1
    }

    // ── Windows ───────────────────────────────────────────────────────────────
    // The handle IS the toplevel object: foreign-toplevel has no id, and the
    // object is what activate() and close() are called on. It is opaque and
    // valid only for this session, which is what CompositorService documents a
    // handle to be.
    readonly property var windows: {
        const out = []
        const src = (ToplevelManager.toplevels && ToplevelManager.toplevels.values) || []
        const active = ToplevelManager.activeToplevel
        for (let i = 0; i < src.length; i++) {
            const t = src[i]
            if (!t || t.parent) continue          // skip dialogs owned by a window
            out.push({
                handle:      t,
                title:       t.title || "",
                appId:       (t.appId || "").trim(),
                workspaceId: -1,                  // not reported by the protocol
                output:      "",
                focused:     t === active,
                x: 0, y: 0, width: 0, height: 0
            })
        }
        return out
    }

    readonly property string focusedTitle: {
        const t = ToplevelManager.activeToplevel
        return (t && t.title && t.title !== "") ? t.title : "Desktop"
    }

    readonly property string focusedAppName: {
        const t = ToplevelManager.activeToplevel
        if (!t) return "Desktop"
        const a = (t.appId || "").trim()
        return a !== "" ? a : ((t.title && t.title !== "") ? t.title : "Desktop")
    }

    // labwc does not say which workspace a window is on. The last window focused
    // on an output is still the one on show there, until the workspace changes:
    // [{ t, ws, screens }], newest first, one entry per output.
    property var _lastFocused: []
    property var _focusedNow:  null
    function _noteFocus() {
        const names = t => (t && t.screens ? Array.from(t.screens) : []).map(s => s ? s.name : "")
        let rest = root._lastFocused
        const add = (t, ws) => {
            const on = names(t)
            rest = [{ t: t, ws: ws, screens: on }].concat(
                rest.filter(e => e.t !== t && !e.screens.some(s => on.indexOf(s) >= 0)))
        }
        // The window losing focus first, with the screens it has now: it may have
        // moved, or been given its screen only after it took the focus.
        const was = root._focusedNow
        const t = ToplevelManager.activeToplevel
        const alive = (ToplevelManager.toplevels && ToplevelManager.toplevels.values) || []
        rest = rest.filter(e => alive.indexOf(e.t) >= 0)
        if (was && was.t !== t && alive.indexOf(was.t) >= 0) add(was.t, was.ws)
        root._focusedNow = t ? { t: t, ws: root.focusedWorkspaceId } : null
        if (t) add(t, root.focusedWorkspaceId)
        root._lastFocused = rest
    }
    property Connections _focusNotes: Connections {
        target: ToplevelManager
        function onActiveToplevelChanged() { root._noteFocus() }
    }
    Component.onCompleted: root._noteFocus()
    function toplevelShown(t) {
        return t === ToplevelManager.activeToplevel
            || root._lastFocused.some(e => e.t === t && e.ws === root.focusedWorkspaceId)
    }

    // foreign-toplevel gives a screen list per window, so the focused output is
    // the screen the active window is on. With no active window there is nothing
    // to report — the bar falls back to its own screen name.
    readonly property string focusedOutput: {
        const t = ToplevelManager.activeToplevel
        if (!t || !t.screens || t.screens.length === 0) return ""
        return t.screens[0].name || ""
    }

    // No named tiling layouts: niri scrolls, labwc floats.
    readonly property string layoutName:        ""
    readonly property int    layoutWindowCount: 0
    readonly property var    layouts:           []
    // No window pixels from outside the compositor here (capability false).
    readonly property var    previewSources:    ({})
    readonly property var    windowLayouts:     ({})

    readonly property string windowBoxScript: ""            // no geometry
    readonly property string outputBoxScript: Boxes.WLR_OUTPUTS

    readonly property string screenShader:     ""

    // ── Night light ───────────────────────────────────────────────────────────
    // gammastep over `zwlr_gamma_control_manager_v1`, which labwc advertises —
    // measured against labwc 0.9.6, headless: the global is in the registry.
    // The ramp itself needs a gamma-capable output, which a headless backend has
    // none of, so a nested run gets "Zero outputs support gamma adjustment" and
    // the process stays up doing nothing. That is a property of the harness, not
    // of labwc.
    //
    // The process is KEPT, not fired and forgotten: wlr-gamma-control restores
    // the original ramp the moment its client disconnects, so a night light that
    // exits is a night light that turns itself off. gammastep knows this — even
    // in one-shot manual mode it prints "Press ctrl-c to stop" and waits.
    readonly property string nightLightProcess: "gammastep"
    function nightLightArgv(kelvin) {
        return ["gammastep", "-m", "wayland", "-O", String(kelvin)]
    }

    // ── Actions ───────────────────────────────────────────────────────────────
    function focusWorkspace(ref) {
        const src = WindowManager.windowsets || []
        const ws = src[ref]
        if (ws && ws.canActivate) ws.activate()
    }

    function focusWindow(handle) {
        if (handle && typeof handle.activate === "function") handle.activate()
    }

    function closeWindow(handle) {
        if (handle && typeof handle.close === "function") handle.close()
    }

    function toggleSpecialWorkspace(name)      { /* unreachable: capability is false */ }
    function moveWindowToWorkspace(handle, ws) { /* unreachable: capability is false */ }
    function toggleOverview()                  { /* unreachable: capability is false */ }
    function setAccentBorder(hex)              { /* unreachable: capability is false */ }
    function syncMotion(scale, reduced)        { /* unreachable: capability is false */ }
    function setGaps(inner, outer)             { /* unreachable: capability is false */ }
    function readGaps(callback)                { callback(false, null) }
    function setLayout(name)                   { /* unreachable: capability is false */ }
    function setKeyboardInterception(on)       { /* unreachable: capability is false */ }
    function setScreenShader(path)             { /* unreachable: capability is false */ }
    function refreshScreenShader()             { /* nothing to read */ }
}
