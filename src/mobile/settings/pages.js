// ─── pages.js ────────────────────────────────────────────────────────────────
// The phone's settings: which pages there are, what is on them, and what a
// search finds. Plain data and functions, so node can ask the same questions
// (tests/mobile-settings-test.js).
// ─────────────────────────────────────────────────────────────────────────────

var PAGES = [
    { id: "network", title: "Network", sub: "Wi-Fi, mobile data, VPN", glyph: "󰤨", file: "NetworkPage.qml",
      items: ["Wi-Fi|wireless internet password", "Airplane mode|flight radio", "Mobile data|sim cellular 4g 5g modem carrier", "VPN|wireguard tunnel"] },
    { id: "devices", title: "Connected devices", sub: "Bluetooth, your computers", glyph: "󰂯", file: "DevicesPage.qml",
      items: ["Bluetooth|headphones buds car speaker pair", "Visible to other devices|discoverable", "Earbuds|noise cancelling ambient equaliser battery sony headphones", "Watch|galaxy wear find ring notifications calls music pair", "Computers|pair laptop remote katana"] },
    { id: "display", title: "Display", sub: "Brightness, colour, size", glyph: "󰃠", file: "DisplayPage.qml",
      items: ["Brightness|backlight", "Dark theme|light mode night", "Night light|warm blue", "App icons|icon style tinted colour monochrome theme", "Size of everything|scale zoom larger text big small", "Screen off after|timeout sleep lock idle"] },
    { id: "touch", title: "Touch and gestures", sub: "Back, bar, keyboard, vibration, motion", glyph: "󰆽", file: "TouchPage.qml",
      items: ["Bottom of the screen|buttons navigation home back swipes gestures easy", "Back swipe|edge left right gesture width", "Hold the bar|pill controls quick settings long press", "Suggest words|keyboard typing autocorrect spelling prediction", "Forget my words|keyboard learned history privacy", "Reduce motion|animation accessibility", "Animation speed|fast slow snappy"] },
    { id: "sound", title: "Sound", sub: "Volume, speaker, microphone", glyph: "󰕾", file: "SoundPage.qml",
      items: ["Volume|loud quiet mute", "Play sound through|output speaker headphones", "Microphone|input level", "Do not disturb|silent quiet hours notifications"] },
    { id: "lock", title: "Lock and privacy", sub: "PIN, app access", glyph: "󰌾", file: "LockPage.qml",
      items: ["Change PIN|password passcode code", "Lock after|timeout screen", "Notifications while locked|lock screen hide private preview", "Microphone access|mute privacy", "App access|permissions camera location"] },
    { id: "hardware", title: "Hardware check", sub: "What works on this phone", glyph: "󰍛", file: "HardwarePage.qml",
      items: ["Touch test|screen digitiser", "Colour test|dead pixel display", "Speaker test|sound tone", "Sensors|camera fingerprint gps nfc vibration torch"] },
    { id: "update", title: "System update", sub: "Rime version, storage", glyph: "󰚰", file: "UpdatePage.qml",
      items: ["Update|upgrade new version", "Version|about release kernel", "Storage|disk space free"] }
];

function page(id) {
    for (var i = 0; i < PAGES.length; i++)
        if (PAGES[i].id === id) return PAGES[i];
    return null;
}

// What was typed, against every page and everything on it. Best first. A word
// that starts a title beats one inside it, and a title beats what it is also
// known as; every word typed has to be found.
function find(query) {
    var words = String(query).toLowerCase().split(/\s+/).filter(function (w) { return w !== ""; });
    if (words.length === 0) return [];
    function score(title, also) {
        var t = title.toLowerCase(), a = also.toLowerCase(), sum = 0;
        for (var i = 0; i < words.length; i++) {
            var w = words[i];
            if (t.indexOf(w) === 0) sum += 4;
            else if (t.search(new RegExp("(^|[ -])" + w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"))) >= 0) sum += 3;
            else if (t.indexOf(w) > 0) sum += 2;
            else if (a.indexOf(w) >= 0) sum += 1;
            else return 0;
        }
        return sum;
    }
    var out = [];
    PAGES.forEach(function (p) {
        var s = score(p.title, "");
        if (s > 0) out.push({ title: p.title, where: p.sub, page: p.id, glyph: p.glyph, score: s + 0.5 });
        p.items.forEach(function (item) {
            var parts = item.split("|"), n = score(parts[0], parts[1]);
            if (n > 0) out.push({ title: parts[0], where: p.title, page: p.id, glyph: p.glyph, score: n });
        });
    });
    // Array.sort is stable: a tie stays in the order of the pages.
    return out.sort(function (x, y) { return y.score - x.score; }).slice(0, 8);
}

// How a wait is said.
function seconds(s) {
    if (s < 60) return s + " seconds";
    return s === 60 ? "1 minute" : (s / 60) + " minutes";
}

// A new PIN or password, before anything is asked to store it. "" is fine.
function pinProblem(current, wanted, again) {
    if (current === "") return "Enter your current PIN or password";
    if (wanted.length < 6) return "Use at least 6 digits or characters";
    if (wanted === current) return "That is the one you have now";
    if (/^(.)\1*$/.test(wanted) || "01234567890".indexOf(wanted) >= 0 || "09876543210".indexOf(wanted) >= 0)
        return "Too easy to guess";
    if (wanted !== again) return "The two new ones are different";
    return "";
}

if (typeof module !== "undefined")
    module.exports = { PAGES: PAGES, page: page, find: find, seconds: seconds, pinProblem: pinProblem };
