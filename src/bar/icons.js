// ─── icons.js ────────────────────────────────────────────────────────────────
// The new top bar's icons, as line drawings in a 24 × 24 box: {s} is stroked
// (1.75 wide, round ends), {f} filled, {d} stroked faintly: the part of a
// readout that is not lit. Drawn rather than taken from the icon font, so
// they share one weight and stay sharp at every scale. BarIcon.qml draws them.
// ─────────────────────────────────────────────────────────────────────────────

function dot(x, y, r) { return "M" + (x - r) + " " + y + "a" + r + " " + r + " 0 1 0 " + 2 * r + " 0a" + r + " " + r + " 0 1 0 " + -2 * r + " 0Z"; }

var WIFI = ["M8.5 15.5a5.5 5.5 0 0 1 7 0", "M5 12a10.5 10.5 0 0 1 14 0", "M2 8.5a15 15 0 0 1 20 0"];
var SPEAKER = "M4 9.5v5h3.5L12 18.5v-13L7.5 9.5Z";
var BELL = "M6 9a6 6 0 0 1 12 0c0 6 2.5 7 2.5 7h-17S6 15 6 9";

var ICONS = {
    chevron:   { s: "m7 10 5 5 5-5" },
    split:     { s: "M5.5 5h13a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2ZM12 5v14M12 12h8.5" },
    main:      { s: "M5.5 5h13a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2ZM14 5v14M14 9.7h6.5M14 14.3h6.5" },
    one:       { s: "M5.5 5h13a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2Z" },
    scroll:    { s: "M3 7v10M21 7v10M9 5h6a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2Z" },
    vpn:       { s: "M12 3 5 6v5.5c0 4.5 3 7.7 7 9.5 4-1.8 7-5 7-9.5V6Z" },
    bluetooth: { s: "m7 7 10 10-5 5V2l5 5L7 17" },
    hotspot:   { s: "M8 15a5 5 0 1 1 8 0M5 18a9 9 0 1 1 14 0", f: dot(12, 12, 1.6) },
    wired:     { s: "M9 3h6v5H9ZM12 8v5M5 13h14M5 13v3M19 13v3M3 16h4v5H3ZM17 16h4v5h-4Z" },
    bell:      { s: BELL + "M10 20a2.2 2.2 0 0 0 4 0" },
    bellOff:   { s: BELL + "M10 20a2.2 2.2 0 0 0 4 0M4 3l16 18" },
    sliders:   { s: "M4 7h10M18 7h2M4 17h2M10 17h10" + dot(16, 7, 2) + dot(8, 17, 2) },
    update:    { s: "M20 11a8 8 0 1 0-1.5 6M20 5v6h-6" },
    restart:   { s: "M12 3v8M7 6.2a8 8 0 1 0 10 0" },
    alert:     { s: "M12 4 2.8 20h18.4ZM12 10v4.5", f: dot(12, 17.2, 1.1) },
    bolt:      { f: "M13.5 2 5 13.5h5.5L9.5 22 19 10h-6Z" },
    scratch:   { s: "M5 8h14v11H5ZM8 5h8" },
    timer:     { s: "M6.5 3.5h11M6.5 20.5h11M7.5 3.5v3.5a4.5 4.5 0 0 0 9 0V3.5M7.5 20.5V17a4.5 4.5 0 0 1 9 0v3.5M12 11.5v1" },
    stopwatch: { s: "M4.5 13.5a7.5 7.5 0 1 0 15 0a7.5 7.5 0 1 0-15 0ZM12 13.5V9.5M10 2.5h4M12 2.5V6" },
    // In the panels.
    moon:        { s: "M20 14.5A8.5 8.5 0 1 1 9.5 4a7 7 0 0 0 10.5 10.5Z" },
    cup:         { s: "M5 9h12v6a5 5 0 0 1-5 5h-2a5 5 0 0 1-5-5ZM17 10h1.5a2.5 2.5 0 0 1 0 5H17M9 3v2.5M13 3v2.5" },
    leaf:        { s: "M5 19C4 10 10 5 20 5c0 10-5 15-13 13M5 21c1-5 4-8 8-10" },
    sun:         { s: "M8 12a4 4 0 1 0 8 0a4 4 0 1 0 -8 0ZM12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4" },
    check:       { s: "m5 12.5 4.5 4.5L19 7.5" },
    prev:        { s: "M18 6v12l-9-6ZM6 6v12" },
    next:        { s: "M6 6v12l9-6ZM18 6v12" },
    chat:        { s: "M4 5h16v11H9l-5 4Z" },
    lock:        { s: "M7.5 10.5h9a2.5 2.5 0 0 1 2.5 2.5v4.5a2.5 2.5 0 0 1 -2.5 2.5h-9a2.5 2.5 0 0 1 -2.5 -2.5v-4.5a2.5 2.5 0 0 1 2.5 -2.5ZM8 10.5V8a4 4 0 0 1 8 0v2.5" },
    power:       { s: "M12 3.5v8M7 6.5a8 8 0 1 0 10 0" },
    logout:      { s: "M14 4H7a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h7M10 12h10M16.5 8.5 20 12l-3.5 3.5" },
    game:        { s: "M7.5 8h9a5 5 0 0 1 4.9 6l-.6 2.7a2.3 2.3 0 0 1-4 .9L15 15.5H9l-1.8 2.1a2.3 2.3 0 0 1-4-.9L2.6 14a5 5 0 0 1 4.9-6ZM8 10.5v3M6.5 12h3M15.5 12h.01M17.5 10.8h.01" },
    windows:     { s: "M4 5.5h7V11H4ZM13 5.5h7V11h-7ZM4 13h7v5.5H4ZM13 13h7v5.5h-7Z" },
    image:       { s: "M6 5h12a2.5 2.5 0 0 1 2.5 2.5v9a2.5 2.5 0 0 1 -2.5 2.5h-12a2.5 2.5 0 0 1 -2.5 -2.5v-9a2.5 2.5 0 0 1 2.5 -2.5ZM4 16.5l4.5-4.5 4 4 2.5-2.5 5 5M14.2 9.5a1.3 1.3 0 1 0 2.6 0a1.3 1.3 0 1 0 -2.6 0Z" },
    search:      { s: "M4.5 11a6.5 6.5 0 1 0 13 0a6.5 6.5 0 1 0 -13 0ZM16 16l4.5 4.5" },
    clipboard:   { s: "M8 5h8a2.5 2.5 0 0 1 2.5 2.5v11a2.5 2.5 0 0 1 -2.5 2.5h-8a2.5 2.5 0 0 1 -2.5 -2.5v-11a2.5 2.5 0 0 1 2.5 -2.5ZM9 5V3.5h6V5M9 11h6M9 15h4" },
    grid:        { s: "M5.5 4h3.5a1.5 1.5 0 0 1 1.5 1.5v3.5a1.5 1.5 0 0 1 -1.5 1.5h-3.5a1.5 1.5 0 0 1 -1.5 -1.5v-3.5a1.5 1.5 0 0 1 1.5 -1.5ZM15 4h3.5a1.5 1.5 0 0 1 1.5 1.5v3.5a1.5 1.5 0 0 1 -1.5 1.5h-3.5a1.5 1.5 0 0 1 -1.5 -1.5v-3.5a1.5 1.5 0 0 1 1.5 -1.5ZM5.5 13.5h3.5a1.5 1.5 0 0 1 1.5 1.5v3.5a1.5 1.5 0 0 1 -1.5 1.5h-3.5a1.5 1.5 0 0 1 -1.5 -1.5v-3.5a1.5 1.5 0 0 1 1.5 -1.5ZM15 13.5h3.5a1.5 1.5 0 0 1 1.5 1.5v3.5a1.5 1.5 0 0 1 -1.5 1.5h-3.5a1.5 1.5 0 0 1 -1.5 -1.5v-3.5a1.5 1.5 0 0 1 1.5 -1.5Z" },
    pin:         { s: "M9 4h6l-1 6 3 3.5H7L10 10ZM12 13.5V20" },
    close:       { s: "m6.5 6.5 11 11M17.5 6.5l-11 11" },
    plus:        { s: "M12 5v14M5 12h14" },
    plane:       { s: "M12 3c1 0 1.5 1 1.5 2.5V10l7 4v2l-7-2v4l2 1.5V21L12 20l-3.5 1v-1.5l2-1.5v-4l-7 2v-2l7-4V5.5C10.5 4 11 3 12 3Z" },
    night:       { s: "M12 3a9 9 0 1 0 9 9M16 3.5v4M14 5.5h4" },
    headphones:  { s: "M4 14v-2a8 8 0 0 1 16 0v2M4 14h3.5v6H6a2 2 0 0 1-2-2ZM20 14h-3.5v6H18a2 2 0 0 0 2-2Z" },
    mic:         { s: "M12 3h0a3 3 0 0 1 3 3v5a3 3 0 0 1 -3 3h-0a3 3 0 0 1 -3 -3v-5a3 3 0 0 1 3 -3ZM5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v3" },
    keyboard:    { s: "M5.5 6.5h13a2.5 2.5 0 0 1 2.5 2.5v6a2.5 2.5 0 0 1 -2.5 2.5h-13a2.5 2.5 0 0 1 -2.5 -2.5v-6a2.5 2.5 0 0 1 2.5 -2.5ZM6.5 10h.01M10 10h.01M14 10h.01M17.5 10h.01M8.5 14h7" },
    phone:       { s: "M9.5 3h5a2.5 2.5 0 0 1 2.5 2.5v13a2.5 2.5 0 0 1 -2.5 2.5h-5a2.5 2.5 0 0 1 -2.5 -2.5v-13a2.5 2.5 0 0 1 2.5 -2.5ZM11 18h2" },
    screen:      { s: "M5 4.5h14a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-8a2 2 0 0 1 2 -2ZM8.5 20h7M12 16.5V20" },
    terminal:    { s: "M5.5 4.5h13a2.5 2.5 0 0 1 2.5 2.5v10a2.5 2.5 0 0 1 -2.5 2.5h-13a2.5 2.5 0 0 1 -2.5 -2.5v-10a2.5 2.5 0 0 1 2.5 -2.5ZM7 9.5l3 2.5-3 2.5M12.5 15H16" },
    folder:      { s: "M3.5 7a2 2 0 0 1 2-2h4l2 2.5h7a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2Z" },
    globe:       { s: "M3.5 12a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0 -17 0ZM3.5 12h17M12 3.5c5 5 5 12 0 17M12 3.5c-5 5-5 12 0 17" },
    music:       { s: "M9 17.5V6l10-2v11.5M4 17.5a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0ZM14 15.5a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0Z" },
    record:      { s: "M3.5 12a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0 -17 0Z", f: "M8.5 12a3.5 3.5 0 1 0 7 0a3.5 3.5 0 1 0 -7 0Z" },
    trash:       { s: "M4.5 7h15M9.5 7V4.5h5V7M6.5 7l1 13h9l1-13" },
    play:        { f: "M7.5 5v14l11-7Z" },
    focus:       { s: "M4 9V5.5A1.5 1.5 0 0 1 5.5 4H9M15 4h3.5A1.5 1.5 0 0 1 20 5.5V9M20 15v3.5a1.5 1.5 0 0 1-1.5 1.5H15M9 20H5.5A1.5 1.5 0 0 1 4 18.5V15" },
    back:        { s: "m14.5 6-6 6 6 6" },
    forward:     { s: "m9.5 6 6 6-6 6" },
    download:    { s: "M12 4v11M7 10.5l5 5 5-5M5 20h14" },
    reboot:      { s: "M4 12a8 8 0 1 0 2.7-6M4 4.5V9h4.5" },
    pause:       { f: "M7.2 5h1.6a1.2 1.2 0 0 1 1.2 1.2v11.6a1.2 1.2 0 0 1-1.2 1.2H7.2A1.2 1.2 0 0 1 6 17.8V6.2A1.2 1.2 0 0 1 7.2 5ZM15.2 5h1.6a1.2 1.2 0 0 1 1.2 1.2v11.6a1.2 1.2 0 0 1-1.2 1.2h-1.6a1.2 1.2 0 0 1-1.2-1.2V6.2A1.2 1.2 0 0 1 15.2 5Z" },
    note:        { s: "M6.5 4h11a2 2 0 0 1 2 2v8l-6 6h-7a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2ZM19.5 14h-4a2 2 0 0 0-2 2v4M8 9h8M8 12.5h4" },
    lid:         { s: "M6 5h12a1.5 1.5 0 0 1 1.5 1.5V15h-15V6.5A1.5 1.5 0 0 1 6 5ZM2.5 18.5h19" },
    filter:      { s: "M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 1 0 0-17ZM12 3.5v17M12 8h7.5M12 12h8.5M12 16h7.5" },
    plug:        { s: "M9 3v5M15 3v5M6 8h12v3a6 6 0 0 1-12 0ZM12 17v4" },
    agent:       { s: "M12 4v3M6 10h12a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2ZM9.5 14.5h.01M14.5 14.5h.01", f: dot(12, 3.5, 1) }
};

// The network as it is: "wifi" with 0 to 3 arcs lit, crossed out when there is none.
function wifi(level, off) {
    var lit = "", dim = "";
    for (var i = 0; i < WIFI.length; i++) { if (!off && i < level) lit += WIFI[i]; else dim += WIFI[i]; }
    return { s: lit + (off ? "M4 3l16 18" : ""), d: dim, f: dot(12, 19, 1.3) };
}
// 0 to 2 waves, or a cross.
function volume(level, muted) {
    if (muted) return { s: SPEAKER + "M16 9.5l5 5M21 9.5l-5 5" };
    return { s: SPEAKER + (level > 0 ? "M16 9a4.2 4.2 0 0 1 0 6" : "") + (level > 1 ? "M18.7 6.3a8 8 0 0 1 0 11.4" : ""),
             d: level > 1 ? "" : level > 0 ? "M18.7 6.3a8 8 0 0 1 0 11.4" : "M16 9a4.2 4.2 0 0 1 0 6M18.7 6.3a8 8 0 0 1 0 11.4" };
}
// The compositor's layout names as pictures.
function layout(name) {
    var n = String(name).toLowerCase();
    return ICONS[n === "master" ? "main" : n === "monocle" ? "one" : n === "scrolling" ? "scroll" : "split"];
}
function icon(name) { return ICONS.hasOwnProperty(name) ? ICONS[name] : ICONS.alert; }

if (typeof module !== "undefined" && module.exports)
    module.exports = { ICONS: ICONS, icon: icon, layout: layout, wifi: wifi, volume: volume, dot: dot };
