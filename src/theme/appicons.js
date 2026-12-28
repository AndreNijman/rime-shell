// The apps a phone starts with, in Rime's own icons: which app has which, and
// the colour each stands on. Everybody else's icon stays the way its maker drew it.
//
// A picture is src/mobile/icons/<sign>.png. The calendar and the clock have
// none: AppIcon draws them, one with today's date and the other in the accent.

var SIGNS = {
    "org.gnome.calls": "phone",
    "sm.puri.chatty": "msg",
    "org.gnome.snapshot": "cam",
    "org.kde.koko": "photo",
    "com.github.neithern.g4music": "music",
    "io.github.rinigus.puremaps": "map",
    "org.gnome.geary": "mail",
    "org.gnome.nautilus": "files",
    "com.toolstack.folio": "note",
    "org.gnome.console": "term",
    "org.gnome.weather": "wx",
    "org.gnome.calculator": "calc",
    "org.gnome.calendar": "cal",
    "org.gnome.clocks": "clock",
    "org.rimeos.clock": "clock",
    "org.rimeos.health": "health",
    "org.rimeos.computers": "pc",
    "org.rimeos.settings": "set",
    "org.rimeos.apps": "store"
};

var GROUNDS = {
    phone: "#2c7a58", msg: "#3f7fd0", cam: "#3b3f4b", photo: "#b5532f", music: "#9c3a5c", map: "#4f7a3f",
    mail: "#5d4a94", files: "#8a6a2c", note: "#c08a1e", term: "#212224", wx: "#4a8fc0", calc: "#4c5262",
    cal: "#fafafa", clock: "#212224", health: "#a83246", pc: "#2d6f86", set: "#fafafa", store: "#5b5fa8"
};
var CALENDAR = { head: "#b8433b", day: "#ffffff", date: "#212224" };
var WHITE = "#ffffff";         // the clock's first digit, and the line round a dark tile

function signOf(id) { return SIGNS[String(id || "").toLowerCase().replace(/\.desktop$/, "")] || ""; }
function groundOf(sign) { return GROUNDS[sign] || ""; }

// The tile every one of them stands on, a square with sides that never quite
// stop curving (n = 4.6), as an SVG path. `inset` is kept free all round, and
// with `down` only what is above that height is drawn.
function tile(size, inset, down) {
    var r = size / 2 - inset, n = 96, out = "", last = down === undefined ? size : down;
    for (var i = 0; i < n; i++) {
        var a = 2 * Math.PI * i / n, c = Math.cos(a), s = Math.sin(a);
        var x = size / 2 + r * (c < 0 ? -1 : 1) * Math.pow(Math.abs(c), 2 / 4.6);
        var y = size / 2 + r * (s < 0 ? -1 : 1) * Math.pow(Math.abs(s), 2 / 4.6);
        out += (i ? "L" : "M") + x.toFixed(2) + " " + Math.min(y, last).toFixed(2);
    }
    return out + "Z";
}

if (typeof module !== "undefined") module.exports = { SIGNS: SIGNS, GROUNDS: GROUNDS, signOf: signOf, groundOf: groundOf, tile: tile };
