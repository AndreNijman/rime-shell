import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../"
import "boxes.js" as Boxes

// ─── NiriBackend ──────────────────────────────────────────────────────────────
// CompositorService's niri adapter. Almost all of the state comes from
// NiriService, which was already a complete niri IPC client before this facade
// existed: one socket, one EventStream request, and no polling at all — the
// initial burst of events *is* the state fetch.
//
// So this file is deliberately thin. It maps NiriService's model into the shape
// CompositorService publishes and owns the action verbs, which NiriService did
// not have beyond focusWorkspace. Duplicating the event handling here to make
// the backend look substantial would mean two clients on one socket.
//
// Actions go out through `niri msg action`, not the socket. The socket carries
// an event stream that this shell must not interleave requests into, and the CLI
// is niri's own supported entry point for one-shot actions.
// ──────────────────────────────────────────────────────────────────────────────

QtObject {
    id: root

    // niri is ready when its event stream has replied, not when this object is
    // constructed: reading workspaces before then gives an empty list, and a
    // workspace strip that renders empty and then pops is worse than one that
    // waits.
    readonly property bool ready: NiriService.ready

    readonly property string displayName: "niri"

    // "niri 26.04" — two components, not three, which is why the facade's
    // extraction treats the patch level as optional.
    readonly property var versionCommand: ["niri", "--version"]

    signal focusMoved()

    // niri says so directly: the event stream reports focus moving between
    // workspaces and between windows as distinct events. No window at all is
    // what it reports while a layer surface has the keyboard, and the same
    // window again once that lets go: nobody has looked elsewhere, and counting
    // it closed every popup that takes the keyboard as it opened (measured).
    property int _lastWindow: -1
    property Connections _focus: Connections {
        target: NiriService
        function onFocusedWorkspaceIdChanged() { root.focusMoved() }
        function onFocusedWindowIdChanged() {
            const id = NiriService.focusedWindowId
            if (id === -1 || id === root._lastWindow) return
            root._lastWindow = id
            root.focusMoved()
        }
    }

    readonly property var capabilities: ({
        workspaces:           true,
        workspaceSwitch:      true,
        // niri has no scratchpad concept at all.
        specialWorkspace:     false,
        windows:              true,
        // The window events carry no absolute screen box, so a picker would be
        // pointing slurp at zeros. False here means the caller falls back to a
        // plain drag-a-rectangle slurp, which is what it did before.
        windowGeometry:       false,
        outputGeometry:       true,
        windowFocus:          true,
        windowMove:           true,
        windowClose:          true,
        // Columns and sizes, not boxes: windowLayouts, for the workspace view.
        windowPlaces:         true,
        windowPreview:        false,
        overview:             true,
        // Border colour and gaps are config.kdl, reloaded from disk — there is
        // no live equivalent of `hyprctl eval`.
        accentBorder:         false,
        gaps:                 false,
        tilingLayout:         false,
        // No submap equivalent: niri cannot be told to route every key to one
        // client, so keybind capture stays off here.
        keyboardInterception: false,
        // niri has no fullscreen-shader hook of any kind.
        screenShader:         false,
        // wlsunset is the wlroots-world equivalent of hyprsunset and would work
        // here through wlr-gamma-control, but Rime does not ship it. Declared
        // false rather than dispatching a binary that is probably absent — the
        // day it ships, this is the one line that changes.
        nightLight:           true,
        keyboardLayouts:     false,
        motion:               false,
        launchEvent:          false,
        shellWindows:         false,
        // The shell writes the binds niri reads (KeybindService._genKdl).
        shellKeybinds:        true
    })

    // Nothing here costs anything — the event stream runs for the workspace
    // strip regardless — so demand is accepted and ignored.
    property bool windowsWanted: false
    property Binding _layoutsWanted: Binding { target: NiriService; property: "layoutsWanted"; value: root.windowsWanted }
    property bool titleWanted:   false
    property bool layoutWanted:  false

    // Both false: the event stream runs for the workspace strip regardless, so
    // windows and the focused title are live whether or not anyone holds a ref.
    // Consumers still take one — the contract is the same everywhere — but the
    // data does not disappear when they let go, which is the difference the
    // facade suite has to assert instead of Hyprland's empties.
    readonly property bool windowsPolled: false
    readonly property bool titlePolled:   false

    // ── State, straight from the event stream ─────────────────────────────────
    // niri's model already has the right shape; `ref` is its 1-based idx, which
    // is what the FocusWorkspace Index reference wants — not the id.
    readonly property var workspaces: {
        const src = NiriService.workspaces
        const out = []
        for (let i = 0; i < src.length; i++) {
            const w = src[i]
            out.push({
                id: w.id, idx: w.idx, ref: w.idx,
                name: w.name, output: w.output,
                isActive: w.isActive, isFocused: w.isFocused, isUrgent: w.isUrgent,
                occupied: true
            })
        }
        return out
    }

    // Workspaces come and go with their windows; there is no fixed grid.
    readonly property int  workspaceSlots:       0
    readonly property bool specialWorkspaceOpen: false
    readonly property var    windows:            NiriService.windows
    readonly property string focusedTitle:       NiriService.focusedTitle

    // The app id, as Hyprland's class and labwc's foreign-toplevel app id.
    // The centre notch used to show the raw window title here while showing the
    // application name on Hyprland — same widget, two different meanings
    // depending on the session. It shows the application on both now.
    readonly property string focusedAppName: {
        const w = NiriService.windows
        for (let i = 0; i < w.length; i++)
            if (w[i].focused && w[i].appId !== "") return w[i].appId
        return "Desktop"
    }
    readonly property int    focusedWorkspaceId: NiriService.focusedWorkspaceId

    // The focused output is whichever workspace holds focus. niri reports the
    // output per workspace, so there is no separate query for it.
    readonly property string focusedOutput: {
        const ws = NiriService.workspaces
        for (let i = 0; i < ws.length; i++)
            if (ws[i].id === NiriService.focusedWorkspaceId)
                return ws[i].output || ""
        return ""
    }

    // No named tiling layouts: niri scrolls, labwc floats.
    readonly property string layoutName:        ""
    readonly property int    layoutWindowCount: 0
    readonly property var    layouts:           []
    // Shown: the active window of a workspace its monitor shows. niri scrolls, so
    // a fullscreen window can be on the visible workspace and out of view. The
    // protocols share no id; app id and title match the two, and the app id alone
    // covers the moment a title has reached one of them and not the other.
    function toplevelShown(t) {
        const app = NiriService.windows.filter(w => w.appId === (t.appId || ""))
        const exact = app.filter(w => w.title === (t.title || ""))
        const ids = (exact.length > 0 ? exact : app).map(w => Number(w.handle))
        if (ids.length === 0) return t === ToplevelManager.activeToplevel
        return NiriService.workspaces.some(w => w.isActive && ids.indexOf(w.activeWindowId) >= 0)
    }

    // niri draws its own overview (toggleOverview); no previews for ours.
    readonly property var    previewSources:    ({})
    readonly property var    windowLayouts:     NiriService.layouts

    readonly property string windowBoxScript: ""            // no geometry
    readonly property string outputBoxScript: Boxes.WLR_OUTPUTS

    readonly property string screenShader:     ""

    // ── Night light ───────────────────────────────────────────────────────────
    // gammastep, the same tool and the same argv as labwc. niri implements
    // `zwlr_gamma_control_manager_v1` against the DRM `GAMMA_LUT` property, so
    // it is advertised on a TTY session and NOT under the nested winit backend —
    // measured on niri 26.04: the global is absent nested, and real gammastep
    // exits 1 with "Failed to start adjustment method: wayland".
    //
    // That is why the facade watches the process rather than trusting the
    // capability. A mechanism that is declared and then refused at runtime is
    // reported as an error the user can read, not as a tile that says it is on.
    readonly property string nightLightProcess: "gammastep"
    function nightLightArgv(kelvin) {
        return ["gammastep", "-m", "wayland", "-O", String(kelvin)]
    }

    // ── Actions ───────────────────────────────────────────────────────────────
    property Process _proc: Process { command: []; running: false }

    function _action(argv) {
        root._proc.command = ["niri", "msg", "action"].concat(argv)
        root._proc.running = false
        root._proc.running = true
    }

    // ref is the workspace index from the model's `idx`, which is what niri's
    // FocusWorkspace Index reference wants — not the `id`.
    //
    // That index is per-monitor, so on a multi-output session it does not
    // uniquely identify a workspace; see the note on CompositorService.workspaces.
    function focusWorkspace(ref) { NiriService.focusWorkspace(ref) }

    function toggleSpecialWorkspace(name) { /* unreachable: capability is false */ }

    function focusWindow(handle) {
        root._action(["focus-window", "--id", String(handle)])
    }

    function closeWindow(handle) {
        root._action(["close-window", "--id", String(handle)])
    }

    function moveWindowToWorkspace(handle, ws) {
        // By the workspace's id, as Hyprland's; and without going along.
        NiriService.action("MoveWindowToWorkspace", { window_id: Number(handle), reference: { Id: Number(ws) }, focus: false })
    }

    function toggleOverview() { root._action(["toggle-overview"]) }

    function setAccentBorder(hex)        { /* unreachable: capability is false */ }
    function syncMotion(scale, reduced)        { /* unreachable: capability is false */ }
    function setGaps(inner, outer)       { /* unreachable: capability is false */ }
    function readGaps(callback)          { callback(false, null) }
    function setLayout(name)             { /* unreachable: capability is false */ }
    function setKeyboardInterception(on) { /* unreachable: capability is false */ }
    function setScreenShader(path)       { /* unreachable: capability is false */ }
    function refreshScreenShader()       { /* nothing to read */ }
}
