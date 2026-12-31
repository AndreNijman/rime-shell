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
    scratch:   { s: "M5 8h14v11H5ZM8 5h8" }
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
