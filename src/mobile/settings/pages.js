// ─── pages.js ────────────────────────────────────────────────────────────────
// The phone's settings: which pages there are, what is on them, and what a
// search finds. Plain data and functions, so node can ask the same questions
// (tests/mobile-settings-test.js).
// ─────────────────────────────────────────────────────────────────────────────

// `group` parts the first page with a whole line. `under` is a page opened from
// another one, and only found there or by a search.
var PAGES = [
    { id: "network", title: "Wi-Fi", also: "network wireless internet", sign: "wifi", group: 0, file: "NetworkPage.qml",
      items: ["Join a network|wifi password wireless internet"] },
    { id: "devices", title: "Bluetooth", also: "connected devices", sign: "bt", group: 0, file: "DevicesPage.qml",
      items: ["Pair a device|bluetooth headphones car speaker", "Visible to other devices|discoverable", "Computers|pair laptop remote"] },
    { id: "mobile", title: "Mobile and VPN", also: "sim cellular network", sign: "cell", group: 0, file: "MobilePage.qml",
      items: ["Airplane mode|flight radio aeroplane", "Mobile data|sim cellular 4g 5g modem carrier", "VPN|wireguard tunnel"] },
    { id: "display", title: "Display", also: "screen", sign: "sun", group: 1, file: "DisplayPage.qml",
      items: ["Brightness|backlight", "Dark theme|light mode night", "Night light|warm blue", "App icons|icon style tinted colour monochrome theme", "Size of everything|scale zoom larger text big small", "Screen off after|timeout sleep lock idle"] },
    { id: "sound", title: "Sound", also: "audio", sign: "vol", group: 1, file: "SoundPage.qml",
      items: ["Volume|loud quiet mute", "Play sound through|output speaker headphones", "Microphone|input level", "Do not disturb|silent quiet hours notifications"] },
    { id: "touch", title: "Touch and gestures", also: "", sign: "hand", group: 1, file: "TouchPage.qml",
      items: ["Bottom of the screen|buttons navigation home back swipes gestures easy", "Back swipe|edge left right gesture width", "Hold the bar|pill controls quick settings long press", "Suggest words|keyboard typing autocorrect spelling prediction", "Forget my words|keyboard learned history privacy", "Vibration|haptics ticks buzz", "Reduce motion|animation accessibility", "Animation speed|fast slow snappy"] },
    { id: "lock", title: "Lock and privacy", also: "security", sign: "lock", group: 1, file: "LockPage.qml",
      items: ["Change PIN|password passcode code", "Lock after|timeout screen", "Notifications while locked|lock screen hide private preview", "Microphone access|mute privacy", "App access|permissions camera location"] },
    { id: "battery", title: "Battery", also: "charge charging", sign: "batt", group: 2, file: "BatteryPage.qml",
      items: ["Battery saver|power low energy", "Battery health|wear capacity worn"] },
    { id: "storage", title: "Storage", also: "disk space free", sign: "disk", group: 2, file: "StoragePage.qml", items: [] },
    { id: "hardware", title: "Hardware check", also: "", sign: "chip", group: 2, file: "HardwarePage.qml",
      items: ["Touch test|screen digitiser", "Colour test|dead pixel display", "Speaker test|sound tone", "Sensors|camera fingerprint gps nfc vibration torch"] },
    { id: "update", title: "System update", also: "upgrade new", sign: "info", group: 2, file: "UpdatePage.qml",
      items: ["Version|about release kernel"] },
    { id: "notes", title: "What's in this update", also: "release notes changelog new", sign: "info", under: "update", file: "NotesPage.qml", items: [] },
    { id: "earbuds", title: "Earbuds", also: "headphones sony", sign: "buds", under: "devices", file: "EarbudsPage.qml",
      items: ["Noise cancelling|earbuds ambient quiet", "Equaliser|earbuds sound bass treble"] },
    { id: "watch", title: "Watch", also: "galaxy wear", sign: "watch", under: "devices", file: "WatchPage.qml",
      items: ["Ring the watch|find lost", "Watch face|clock dial", "Pair a watch|galaxy wear", "Notifications on the watch|calls music"] }
];

function page(id) {
    for (var i = 0; i < PAGES.length; i++)
        if (PAGES[i].id === id) return PAGES[i];
    return null;
}

// The pages one is reached through, itself last. [] is the first page.
function chain(id) {
    var p = page(id);
    return p === null ? [] : p.under ? [p.under, id] : [id];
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
        var s = score(p.title, p.also), on = p.under ? page(p.under).title : "";
        if (s > 0) out.push({ title: p.title, where: on, page: p.id, sign: p.sign, score: s + 0.5 });
        p.items.forEach(function (item) {
            var parts = item.split("|"), n = score(parts[0], parts[1]);
            if (n > 0) out.push({ title: parts[0], where: p.title, page: p.id, sign: p.sign, score: n });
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
    module.exports = { PAGES: PAGES, page: page, chain: chain, find: find, seconds: seconds, pinProblem: pinProblem };
