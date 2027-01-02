// What the new look's Settings search finds (SettingsLook): every row a person
// can go to, by the page it is on. The launcher reads the same list while that
// look is on; the classic one has search.js's SETTINGS.
//
// "Section|Row|words" lists the rows of one section. The row's label is where
// the search lands (CfgScroll.jumpTo); a row whose label is on its page twice
// is reached through its section. "@" in front of a row marks one that is there
// only on some computers: tests/settings-look-test.qml lets those be missing.
// "@drift:" is one that only that bar has: with another it is not found.
var PAGES = {
    appearance: [
        ["Top bar", "Design|bar drift floe thaw classic legacy experimental"],
        ["Wallpaper", "Wallpaper|background picture desktop image look again rescan"],
        ["Colours", "Light or dark|theme mode", "Colour scheme|matugen material palette theme", "Palette|accent colour color swatches"],
        ["Login and lock screens", "Style|login screen greeter lockscreen drift classic legacy", "Background|lock screen lockscreen picture image"],
        ["Profile picture", "Picture|avatar me account photo profile"],
        ["Shape", "Corner radius|rounding round corners", "Bar height|top bar size thickness", "@drift:Bar corners|radius round plate", "@drift:Edge curve|drift fillet flare", "@drift:Slant|drift cut angle", "@drift:Gap beside the clock|drift spacing", "@floe:Bar corners|radius round plate", "@floe:Gap between shapes|floe spacing", "@floe:Distance from the edge|floe float margin", "Reset the shape|defaults corners"]
    ],
    layout: [
        ["Size of the Shell", "Scaling|zoom dpi bigger smaller interface size mode", "@Size|factor scale", "@Measure from|scale from screen monitor"],
        ["Top bar", "Volume percentage|bar number", "Battery percentage|bar number"],
        ["Clock", "Time format|12 24 hour clock", "Show seconds|clock", "Show the date|clock day"],
        ["Motion", "Reduce motion|animation accessibility", "Speed|animation motion quick slow", "Fine-tune the duration|animation scale motion"],
        ["Spacing", "Gap between windows|element gap spacing", "Space at the screen edge|exclusion gap bar"],
        ["Panel sizes", "Dashboard height|size", "Notifications width|size"],
        ["Notifications", "Do not disturb|dnd quiet silence mute", "History|notifications clear all stored"],
        ["Defaults", "Reset this page|defaults motion spacing"]
    ],
    display: [
        ["Arrangement", "@Arrangement|monitor position order drag screen second", "@Recommended scales|mixed density size"],
        ["", "@Use this screen|enabled monitor output turn off", "@Resolution|mode pixels 1080p 1440p 4k", "@Refresh rate|hz hertz 60 120 144 165 240", "@Scale|zoom bigger hidpi fractional", "@Rotation|rotate portrait landscape", "@Variable refresh rate|vrr freesync adaptive sync", "@Position|arrangement x y"],
        ["Brightness and night light", "@Brightness|dim light backlight", "Night light|blue light warm", "Warmth|temperature kelvin night light"],
        ["Colour profiles", "@Colour service|icc profile colord", "@Calibration curve|icc vcgt gamma"]
    ],
    sound: [
        ["Output", "@Volume|audio louder quieter", "@Mute|silence audio", "@Play through|output device speakers headphones hdmi"],
        ["Microphone", "@Level|input mic volume", "@Mute the microphone|mic input", "@Listen with|input device microphone"],
        ["Apps", "Apps|volume mixer each app"]
    ],
    input: [
        ["Touchpad", "Tap to click|touchpad trackpad", "@Tap and drag|touchpad", "@Drag lock|touchpad", "@Two and three finger taps|button map middle right", "Touchpad > Natural scrolling|reverse", "Scroll with|method edge two finger", "Touchpad > Scroll speed|factor", "Pressing|click method button areas", "Touchpad > Pointer speed|sensitivity", "Touchpad > Acceleration|flat adaptive", "Ignore while typing|disable palm", "Three finger drag|gesture", "Touchpad > Middle click with both buttons|emulation", "Touchpad > Left handed|swap buttons"],
        ["Mouse", "Mouse > Natural scrolling|reverse", "Mouse > Scroll speed|wheel", "Mouse > Pointer speed|sensitivity", "Mouse > Acceleration|flat adaptive", "Mouse > Middle click with both buttons|emulation", "Mouse > Left handed|swap buttons"],
        ["Keyboard", "@Layout|language german turkish english", "Repeat speed|rate", "Wait before repeating|delay"],
        ["Each device", "@Each device|per device own settings"],
        ["In this session", "Settings in effect|compositor reported values", "Reset this page|defaults"]
    ],
    keybinds: [["", "Shortcuts|keybind keybinds hotkey binding keyboard keys"]],
    privacy: [["", "@What apps can use|camera microphone location files permission screen background"]],
    firewall: [["", "Firewall|ports blocked open incoming"]],
    agents: [["What a new session can reach", "Always unrestricted agents|sandbox permission"], ["Running now", "Running now|agent sessions"]],
    "remote-devices": [["", "Paired devices|phone revoke remove"]],
    "remote-pair": [["", "Pair a device|qr code phone scan"]],
    power: [
        ["Power mode", "Mode|profile tier saver balanced performance", "Switch with the charger|battery plugged automatic"],
        ["Battery", "@Stop charging at|limit threshold charge battery"]
    ],
    lid: [["", "When the lid closes|keep working follow live work always suspend sleep"], ["Right now", "@Right now|temperature vpn battery inhibitor"], ["Last time the lid was closed", "@Last time the lid was closed|report"]],
    data: [
        ["Disks", "Disks|storage space drive usage"], ["Memory", "Memory|ram swap"],
        ["Clipboard", "Clipboard history|clear wipe pins copy"],
        ["Screen recordings", "Record the microphone|audio screen recording", "Record what the computer plays|system audio screen recording", "Save recordings in|folder path"],
        ["Folders", "Folders|config cache wallpapers path"]
    ],
    gaming: [["", "@Gaming Mode|steam session controller performance speed"]],
    desktops: [["", "@Other desktops|gnome kde plasma cosmic install"]],
    updates: [["", "Update now|upgrade version new", "Read the notes after each update|open what's new release notes changelog"], ["In a terminal", "See the plan first|show the plan dry run", "Explain the last update|why restart"]],
    about: [["", "About Rime|version release"], ["This computer", "This computer|system info kernel distro uptime packages hostname"], ["Links", "Website|rimeos.com", "Source code|github repository", "Thanks to Brain_Shell|credits"]],
    recovery: [["Health", "@Health|doctor check"], ["Repair", "@Repair automatically|fix"], ["Go back to the previous version", "@Start the previous version again|rollback deployment", "@Keep the current version|pin"],
               ["Ways back in", "@Ways back in|rescue boot"], ["Hardware check", "@Hardware check|doctor diagnostics"], ["Start over", "@Reset Rime for this account|factory defaults"]],
    blueprint: [["", "@Blueprint|declarative machine export apply differs reproduce"], ["Apps", "@Add an app|blueprint package flatpak"], ["Programming languages", "@Languages this computer should have|blueprint toolchain"]],
    misc: [
        ["Terminal", "Default terminal|console emulator ghostty alacritty"], ["App search", "WolframAlpha key|appid calculator answers launcher"],
        ["Session", "Window manager|compositor hyprland niri labwc", "@Hyprland settings file|config lua", "Reload the Shell|restart quickshell"],
        ["Agents", "Agent features|ai assistant claude codex coding"],
        ["Resets", "Reset all shortcuts|keybinds defaults", "Reset look and layout|appearance defaults"]
    ]
};

// The list as rows: { page, section, name, jump, keywords, sometimes, bar }.
var ROWS = (function () {
    var out = [];
    for (var page in PAGES)
        PAGES[page].forEach(function (sec) {
            sec.slice(1).forEach(function (line) {
                var some = line.charAt(0) === "@", cut = line.indexOf("|");
                var own = /^@(drift|floe|thaw):/.exec(line);
                var jump = line.slice(own ? own[0].length : some ? 1 : 0, cut), at = jump.indexOf(" > ");
                out.push({ page: page, section: sec[0], name: at < 0 ? jump : jump.slice(at + 3), jump: jump,
                           keywords: line.slice(cut + 1), sometimes: some, bar: own ? own[1] : "" });
            });
        });
    return out;
})();

function startsWord(text, w) {
    return text.split(/[\s(,.]+/).some(function (y) { return y.indexOf(w) === 0; });
}
// How well a row answers all the words typed; 0 when one of them is not in it.
function rate(label, other, words) {
    var l = label.toLowerCase(), o = other.toLowerCase(), s = 0;
    for (var i = 0; i < words.length; i++) {
        var x = words[i];
        if (l.indexOf(x) === 0) s += 6;
        else if (startsWord(l, x)) s += 4;
        else if (x.length > 2 && l.indexOf(x) >= 0) s += 2;
        else if (startsWord(o, x)) s += 1;
        else return 0;
    }
    return s;
}
// Whether the bar in use (SettingsService.barStyle) has this row.
function has(row, bar) { return row.bar === "" || bar === undefined || row.bar === bar; }
// The best thirty, pages and rows together. `pages` is PageRegistry.pages.
function find(query, pages, bar) {
    var words = String(query).trim().toLowerCase().split(/\s+/).filter(function (w) { return w !== ""; });
    if (words.length === 0) return [];
    var out = [], n = 0;
    pages.forEach(function (p) {
        var s = rate(p.title, p.subtitle, words);
        if (s > 0) out.push({ s: s + 1.5, n: n++, page: p.id, title: p.title, where: p.group, art: p.art, jump: "" });
        ROWS.forEach(function (r) {
            if (r.page !== p.id || r.name === p.title || !has(r, bar)) return;
            var t = rate(r.name, r.keywords + " " + r.section, words);
            if (t > 0) out.push({ s: t, n: n++, page: p.id, title: r.name, art: p.art, jump: r.jump,
                                  where: p.title + (r.section !== "" && r.section !== p.title && r.section !== r.name ? ", " + r.section : "") });
        });
    });
    out.sort(function (a, b) { return b.s - a.s || a.n - b.n; });
    return out.slice(0, 30);
}

if (typeof module !== "undefined") module.exports = { PAGES: PAGES, ROWS: ROWS, rate: rate, has: has, find: find };
