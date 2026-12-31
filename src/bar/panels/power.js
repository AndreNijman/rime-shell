// The words of the Rime menu. What each action runs is services/PowerActions.qml.
var ORDER = ["lock", "suspend", "logout", "gamingmode", "windows", "reboot", "shutdown"];
var WORDS = {
    lock:       { icon: "lock",    name: "Lock" },
    suspend:    { icon: "moon",    name: "Sleep" },
    logout:     { icon: "logout",  name: "Log out",     ask: "Log out?",                yes: "Log out",     bad: false,
                  text: "Save your work first. Open apps will close." },
    gamingmode: { icon: "game",    name: "Gaming Mode", ask: "Switch to Gaming Mode?",  yes: "Switch",      bad: false,
                  text: "Save your work first. The desktop closes and Steam opens full screen. Quitting Steam brings you back." },
    windows:    { icon: "windows", name: "Windows",     ask: "Restart into Windows?",   yes: "Restart",     bad: true,
                  text: "Save your work first. Open apps will close. The next restart after that comes back to Rime." },
    reboot:     { icon: "reboot",  name: "Restart",     ask: "Restart?",                yes: "Restart",     bad: true,
                  text: "Save your work first. Open apps will close." },
    shutdown:   { icon: "power",   name: "Shut down",   ask: "Shut down?",              yes: "Shut down",   bad: true,
                  text: "Save your work first. Open apps will close." }
};
var NONE = { icon: "power", name: "", ask: "", yes: "", bad: false, text: "" };

function words(action) { return WORDS.hasOwnProperty(action) ? WORDS[action] : NONE; }
// Anything this list does not know asks as well.
function asks(action) { return action !== "lock" && action !== "suspend"; }

// "SUPER + SHIFT + W" as "Super Shift W".
var KEYS = { SLASH: "/", ESCAPE: "Esc", COMMA: ",", PERIOD: ".", MINUS: "-", EQUAL: "=" };
function keys(text) {
    return String(text || "").split("+").map(function (w) {
        w = w.trim();
        if (KEYS.hasOwnProperty(w.toUpperCase())) return KEYS[w.toUpperCase()];
        return w.length > 1 ? w.charAt(0).toUpperCase() + w.slice(1).toLowerCase() : w.toUpperCase();
    }).filter(function (w) { return w !== ""; }).join(" ");
}

// Seconds since the start, in its largest unit.
function upFor(seconds) {
    if (!(seconds >= 0)) return "";
    var units = [[86400, "day"], [3600, "hour"], [60, "minute"]];
    for (var i = 0; i < units.length; i++) {
        var n = Math.floor(seconds / units[i][0]);
        if (n > 0) return "up " + n + " " + units[i][1] + (n > 1 ? "s" : "");
    }
    return "just started";
}

if (typeof module !== "undefined" && module.exports)
    module.exports = { ORDER: ORDER, words: words, asks: asks, keys: keys, upFor: upFor };
