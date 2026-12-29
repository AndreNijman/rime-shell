// The apps a phone starts with, in Rime's own icons: which app has which.
// Everybody else's icon stays the way its maker drew it.
//
// Each is one shape in one colour, cut on the line of Rime's mark:
// src/mobile/icons/<sign>.png in white and <sign>-day.png in ink. What they stand
// on is a picture as well, on-<colour>.png, so that a screen full of them is
// drawn in one go. The calendar has no picture: AppIcon writes today's date.

var SIGNS = {
    "org.gnome.calls": "phone",
    "sm.puri.chatty": "msg",
    "firefox": "web",
    "org.mozilla.firefox": "web",
    "org.gnome.snapshot": "cam",
    "org.kde.koko": "photo",
    "com.github.neithern.g4music": "music",
    "io.github.rinigus.puremaps": "map",
    "org.gnome.geary": "mail",
    "org.gnome.nautilus": "files",
    "org.gnome.contacts": "contacts",
    "org.gnome.world.secrets": "keys",
    "org.gnome.showtime": "video",
    "org.gnome.papers": "doc",
    "org.kde.krecorder": "rec",
    "com.toolstack.folio": "note",
    "org.gnome.console": "term",
    "org.gnome.weather": "wx",
    "org.gnome.calculator": "calc",
    "org.gnome.calendar": "cal",
    "org.gnome.clocks": "clock",
    "org.rimeos.camera": "cam",
    "org.rimeos.clock": "clock",
    "org.rimeos.health": "health",
    "org.rimeos.computers": "pc",
    "org.rimeos.settings": "set",
    "org.rimeos.apps": "store"
};

function signOf(id) { return SIGNS[String(id || "").toLowerCase().replace(/\.desktop$/, "")] || ""; }

// What an icon can stand on, by its colour. Anything else is a plain rounded square.
var GROUNDS = ["#262626", "#ffffff", "#343434", "#e9e6df", "#1c1310"];

if (typeof module !== "undefined") module.exports = { SIGNS: SIGNS, GROUNDS: GROUNDS, signOf: signOf };
