pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "compositorPin.js" as Pin

// ─── Compositor ───────────────────────────────────────────────────────────────
// Single source of truth for which Wayland compositor the shell is running under.
// The rest of the shell branches on isHyprland / isNiri so Hyprland-only features
// can degrade gracefully on niri.
//
// Detection order (startup, from environment):
//   HYPRLAND_INSTANCE_SIGNATURE set → "hyprland"
//   NIRI_SOCKET                 set → "niri"
//   XDG_CURRENT_DESKTOP ~ labwc     → "labwc"
//   none of the above               → ""  (unknown; compositor-specific paths off)
//
// Manual override: the optional "compositor" key in
//   ~/.config/rime-shell/src/user_data/config_Provider.json
// wins over detection only when that compositor is actually here (its own
// signal is in the environment) or nothing was detected; otherwise it is
// ignored and `overrideIgnored` says so. compositorPin.js holds the rule.
// Values: "hyprland" | "niri" | "labwc" | "auto"/"" (= use detection).
// Written by the Config → Misc page through setOverride(); any other key in
// the file is preserved on every write.
// ──────────────────────────────────────────────────────────────────────────────

QtObject {
    id: root

    // ── Environment probes ────────────────────────────────────────────────────
    readonly property string _hyprSig:  Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
    readonly property string _niriSock: Quickshell.env("NIRI_SOCKET") || ""
    readonly property string _desktop:  (Quickshell.env("XDG_CURRENT_DESKTOP") || "").toLowerCase()

    // Auto-detected compositor from the environment.
    //
    // The neither-branch used to return "hyprland", commented "degrades
    // nothing". It degrades plenty: on sway, river, KDE Wayland or GNOME every
    // isHyprland consumer went live, so LayoutDisplayer polled `hyprctl -j
    // activeworkspace` every 4s forever and KeybindService appended include
    // lines to a Hyprland config at startup. It now returns "" (unknown) so
    // Hyprland-only paths stay off. XDG_CURRENT_DESKTOP is consulted first so a
    // shell launched from a systemd unit that did not inherit
    // HYPRLAND_INSTANCE_SIGNATURE is still recognised.
    // labwc has no equivalent of HYPRLAND_INSTANCE_SIGNATURE or NIRI_SOCKET —
    // by design it exposes no IPC socket at all and is controllable only
    // through Wayland protocols — so XDG_CURRENT_DESKTOP is the only signal.
    // labwc sets it to "labwc:wlroots".
    readonly property string detected:
        _hyprSig  !== ""                 ? "hyprland"
      : _niriSock !== ""                 ? "niri"
      : _desktop.indexOf("hyprland") >= 0 ? "hyprland"
      : _desktop.indexOf("niri")     >= 0 ? "niri"
      : _desktop.indexOf("labwc")    >= 0 ? "labwc"
      :                                    ""

    // False when the shell is running under something that is neither Hyprland
    // nor niri — the signal for "skip compositor-specific behaviour entirely".
    readonly property bool isKnown: name !== ""

    // Manual override loaded from config_Provider.json ("" / "auto" = detect).
    property string overrideName: ""

    // ── Public API ────────────────────────────────────────────────────────────
    // The compositors this shell has explicit support for. Anything else stays
    // unknown so compositor-specific paths remain off rather than guessing.
    function isValidName(n) {
        return n === "hyprland" || n === "niri" || n === "labwc"
    }

    // Whether the environment carries each compositor's own signal. Not the
    // same question as `detected`, which picks one: a nested niri inside
    // Hyprland carries both, and that is the case a pin exists to settle.
    readonly property var _present: ({
        hyprland: _hyprSig  !== "" || _desktop.indexOf("hyprland") >= 0,
        niri:     _niriSock !== "" || _desktop.indexOf("niri")     >= 0,
        labwc:    _desktop.indexOf("labwc") >= 0
    })

    readonly property var _resolved:
        Pin.resolve(detected, root.isValidName(overrideName) ? overrideName : "", _present)

    // Resolved compositor — a pin compositorPin.js allows, otherwise detection.
    readonly property string name: _resolved.name

    // True when config_Provider.json pins a compositor that is not the one
    // running. The pin is left in the file (it is the user's, and a login on
    // that compositor honours it again); Settings says it is being ignored.
    readonly property bool overrideIgnored: _resolved.ignored
    onOverrideIgnoredChanged: if (overrideIgnored)
        console.warn("Rime Shell: ignoring the \"" + overrideName + "\" compositor pin in config_Provider.json; "
                     + "this session is " + (detected || "unknown"))

    // ── How a compositor is NAMED, and to whom ────────────────────────────────
    // Three names exist in this shell and collapsing any two of them is a bug:
    //
    //   `name` / `detected` / `overrideName`  — the ID. "hyprland" | "niri" |
    //       "labwc". It is what config_Provider.json stores, what detection
    //       produces and what every consumer branches on. It is not English and
    //       is not for reading.
    //   `CompositorService.displayName`       — the ADAPTER's own name,
    //       forwarded verbatim from whichever backend is loaded, spelled the way
    //       that project spells it. It is what the About panel writes down, and
    //       check-compositor-backends.sh and compositor-facade-test.qml both pin
    //       that contract. Do not repurpose it.
    //   `presentedName(id)`                   — the PRODUCT name, below.
    //
    // Each desktop under its project's name, spelled as the project spells it:
    // Hyprland, niri, labwc. These are the names the login screen's session
    // picker shows for the same three desktops (rime-os ships them as the
    // entries' Name= in /usr/share/wayland-sessions), so Settings and the
    // login screen agree. Keep them identical across the two repos. Until
    // 2026-12 both said "Tiling", "Scrolling" and "Floating" instead.
    //
    // The word is also each ADAPTER's displayName today, but the two stay
    // separate contracts: displayName is whatever the loaded backend says,
    // and this is what Settings shows for an id, loaded or not. The id is
    // never shown as such ("hyprland" is not how Hyprland spells its name);
    // niri's and labwc's ids happen to be spelled like their names.
    //
    // An unknown id returns "" rather than a guess. The caller decides what to
    // say about a compositor this shell does not support; an invented name
    // would be worse than none.
    function presentedName(n) {
        return n === "hyprland" ? "Hyprland"
             : n === "niri"     ? "niri"
             : n === "labwc"    ? "labwc"
             :                    ""
    }

    // The resolved compositor's product name, or "" when it is one this shell
    // does not support.
    readonly property string modeName: root.presentedName(root.name)

    readonly property bool isHyprland: name === "hyprland"
    readonly property bool isNiri:     name === "niri"
    readonly property bool isLabwc:    name === "labwc"

    // $NIRI_SOCKET path (empty off niri) — consumed by NiriService.
    readonly property string niriSocket: _niriSock

    // ── config_Provider.json (override persistence) ───────────────────────────
    readonly property string _cfgPath:
        Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/config_Provider.json"

    // Last parsed file contents — cloned on write so sibling keys never drop.
    property var _cfgData: ({})

    property var _cfgFile: FileView {
        id: cfgFile
        path: root._cfgPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root._parse(cfgFile.text())
    }

    function _parse(jsonString) {
        if (!jsonString || jsonString === "") return
        try {
            var data = JSON.parse(jsonString)
            root._cfgData = data
            root.overrideName = root.isValidName(data.compositor) ? data.compositor : ""
        } catch (e) {
            console.error("Rime Shell: Compositor failed to parse config_Provider.json")
        }
    }

    // Persist the override. mode: "hyprland" | "niri" | "auto" (clears the key).
    property var _writeProc: Process { command: []; running: false }

    function setOverride(mode) {
        // Clone existing keys so anything else in the file survives.
        var data = {}
        var ks = Object.keys(root._cfgData || {})
        for (var i = 0; i < ks.length; i++) data[ks[i]] = root._cfgData[ks[i]]

        if (root.isValidName(mode)) data.compositor = mode
        else                        delete data.compositor

        root._cfgData     = data
        root.overrideName = root.isValidName(mode) ? mode : ""

        var json = JSON.stringify(data, null, 2)
        // JSON + path go in as positional args — never spliced into the script.
        root._writeProc.command = ["bash", "-c",
            "mkdir -p \"$(dirname \"$2\")\" && printf '%s' \"$1\" > \"$2\"",
            "--", json, root._cfgPath]
        root._writeProc.running = false
        root._writeProc.running = true
    }
}
