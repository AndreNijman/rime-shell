// ─── earbuds.js ──────────────────────────────────────────────────────────────
// What `rime-buds watch` says (rime-os docs/nixos/earbuds.md), as the phone
// shows it. Plain functions (tests/mobile-earbuds-test.js). null is "the earbuds
// do not have it, or it was not read yet", and shows as nothing, never as off.
// ─────────────────────────────────────────────────────────────────────────────

var SCHEMA = 1;

function parse(line) {
    try {
        var s = JSON.parse(line);
        return s && s.v === SCHEMA ? s : null;
    } catch (e) { return null; }
}

function connected(s) { return !!(s && s.daemon && s.device && s.device.connected); }

// [{ part, text, level, charging, low }]. The case speaks through an earbud that
// is in it: with both worn, what it said last is what it had then.
function batteries(s) {
    if (!connected(s)) return [];
    var one = function (part, c) {
        return { part: part, level: c.level, charging: c.charging, low: c.level <= 20 && !c.charging,
                 text: part + " " + c.level + "%" + (c.charging ? ", charging" : "") };
    };
    var b = s.battery || {}, out = [];
    if (b.left) out.push(one("Left", b.left));
    if (b.right) out.push(one("Right", b.right));
    if (b.case) out.push(s.wearing && s.wearing.left && s.wearing.right ? one("Case, last seen", { level: b.case.level, charging: false }) : one("Case", b.case));
    if (out.length === 0 && typeof s.device.bluez_battery === "number")
        out.push(one("Earbuds", { level: s.device.bluez_battery, charging: false }));
    return out;
}

// Both in a few words, for a switch: "92%, quiet". The emptier one counts.
function brief(s) {
    var b = connected(s) && s.battery || {}, l = [b.left, b.right].filter(function (c) { return c; }).map(function (c) { return c.level; });
    var mode = ({ nc: "quiet", ambient: "ambient" })[connected(s) && value(s, "noise")];
    return [l.length > 0 ? Math.min.apply(null, l) + "%" : "", mode || ""].filter(function (w) { return w; }).join(", ");
}

// Why the controls cannot be used, or "". The earbuds ignore a noise change
// while neither is worn, so that is said and not tried.
function trouble(s) {
    if (!connected(s)) return "";
    if (s.disabled) return "The controls are turned off on this phone";
    if (s.link === "busy") return "Another phone, computer or app is using the controls";
    if (s.link === "failed") return "The controls did not answer";
    return "";
}
function notWorn(s) { return !!(s && s.wearing && !s.wearing.left && !s.wearing.right); }

// The ambient level on a bar from 0 to 1, and back.
function levelToBar(level, range) { return range[1] > range[0] ? (level - range[0]) / (range[1] - range[0]) : 0; }
function barToLevel(v, range) { return Math.round(range[0] + Math.max(0, Math.min(1, v)) * (range[1] - range[0])); }

// The setting's value in the state, by the name `rime-buds set` gives it.
function value(s, setting) {
    if (!s) return null;
    var n = s.noise || {}, t = s.touch || {}, q = s.equaliser || {};
    var v = ({ "noise": n.mode, "ambient-level": n.ambient_level, "auto-ambient": n.auto_ambient, "focus-on-voice": n.focus_on_voice,
               "equaliser": q.preset, "equaliser-bands": q.bands, "touch-left": t.left, "touch-right": t.right })[setting];
    if (v === undefined) v = s[setting.replace(/-/g, "_")];
    return v === undefined ? null : v;
}

function same(a, b) { return JSON.stringify(a) === JSON.stringify(b); }

// The words after `rime-buds set`. Gains may start with a minus, so "--" goes
// before the values. A list that went through a QML property is not an Array.
function args(setting, v) {
    var words = v !== null && typeof v === "object" ? Array.prototype.map.call(v, String) : [typeof v === "boolean" ? (v ? "on" : "off") : String(v)];
    return ["rime-buds", "set", setting, "--"].concat(words);
}

// `rime-buds: ` and the chain of causes are for a log.
function problem(stderr) {
    var line = String(stderr).trim().split("\n").pop().replace(/^rime-buds: /, "");
    return line === "" ? "The earbuds did not make the change" : line[0].toUpperCase() + line.slice(1);
}

var PRESETS = { "off": "Off", "game": "Game", "heavy": "Heavy", "clear": "Clear", "hard": "Hard", "soft": "Soft",
                "custom": "Manual", "user-1": "Custom 1", "user-2": "Custom 2" };
function presets(s) {
    return ((s && s.caps && s.caps.equaliser_presets) || []).map(function (p) { return { value: p, label: PRESETS[p] || p }; });
}
function editable(preset) { return preset === "custom" || preset === "user-1" || preset === "user-2"; }
var BANDS = ["31", "63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"];
function gain(g) { return (g > 0 ? "+" : "") + g; }

// What a tap on a device in the earbuds' own list does.
function deviceDetail(d) { return d.playing ? "Playing" : d.connected ? "Connected, tap to play from it" : "Tap to connect"; }

if (typeof module !== "undefined")
    module.exports = { parse: parse, connected: connected, batteries: batteries, brief: brief, trouble: trouble, notWorn: notWorn, levelToBar: levelToBar,
                       barToLevel: barToLevel, value: value, same: same, args: args, problem: problem, presets: presets, editable: editable,
                       BANDS: BANDS, gain: gain, deviceDetail: deviceDetail };
