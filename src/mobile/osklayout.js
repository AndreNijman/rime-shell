// ─── osklayout.js ────────────────────────────────────────────────────────────
// The on-screen keyboard's keys: what they are, where they go and which one a
// finger hit. Plain functions, shared with tests/mobile-logic-test.js.
//
// A key: { kind, label, upper, alts, w, x, y, width, height }. kind is "char",
// or the name of what the key does. Widths are in tenths of the row's keys.
// ─────────────────────────────────────────────────────────────────────────────

var ALTS = {
    a: "àáâäãåā", c: "ç", e: "èéêëē", i: "ìíîïī", n: "ñ", o: "òóôöõøō", s: "ßš",
    u: "ùúûüū", y: "ýÿ", z: "ž", "-": "–—", "$": "€£¥", ".": "…", "'": "‘’", "\"": "“”", "?": "¿", "!": "¡"
};

function chars(s) {
    return s.split("").map(function (c) {
        return { kind: "char", label: c, upper: c.toUpperCase(), alts: ALTS[c] || "", w: 1 };
    });
}
function special(kind, label, w) { return { kind: kind, label: label, upper: label, alts: "", w: w }; }
function gap(w) { return { kind: "gap", label: "", upper: "", alts: "", w: w }; }

function bottomRow(page, purpose) {
    // text-input-v3 purposes: 5 url, 6 email.
    var left = purpose === "email" ? "@" : purpose === "url" ? "/" : ",";
    return [special("page", page === "letters" ? "?123" : "ABC", 1.5)]
        .concat(chars(left), [special("space", "", 5)], chars("."), [special("enter", "", 1.5)]);
}

function rows(page, purpose) {
    if (page === "pad")
        return [
            chars("123").concat([special("backspace", "", 1)]),
            chars("456").concat(chars("-")),
            chars("789").concat([special("space", "", 1)]),
            [special("page", "ABC", 1)].concat(chars("0."), [special("enter", "", 1)])
        ];
    if (page === "symbols")
        return [
            chars("1234567890"),
            chars("@#$%&-+()/"),
            [special("more", "=\\<", 1.5)].concat(chars("*\"':;!?"), [special("backspace", "", 1.5)]),
            bottomRow(page, purpose)
        ];
    if (page === "more")
        return [
            chars("~`|•√π÷×§∆"),
            chars("£€¥^°={}\\_"),
            [special("more", "?123", 1.5)].concat(chars("[]<>©™…"), [special("backspace", "", 1.5)]),
            bottomRow(page, purpose)
        ];
    return [
        // Held, the top row is the digits; the accents are beside them.
        chars("qwertyuiop").map(function (k, i) { k.digit = "1234567890"[i]; k.alts = k.digit + k.alts; return k; }),
        [gap(0.5)].concat(chars("asdfghjkl"), [gap(0.5)]),
        [special("shift", "", 1.5)].concat(chars("zxcvbnm"), [special("backspace", "", 1.5)]),
        bottomRow(page, purpose)
    ];
}

var CONTROL_ROW = [
    special("Escape", "Esc", 1), special("Tab", "Tab", 1), special("ctrl", "Ctrl", 1), special("alt", "Alt", 1),
    special("Left", "←", 1), special("Down", "↓", 1), special("Up", "↑", 1), special("Right", "→", 1)
];

// Every key with its rectangle, filling width x height.
function place(page, purpose, control, width, height) {
    var all = rows(page, purpose);
    if (control) all = [CONTROL_ROW].concat(all);
    var out = [], h = height / all.length;
    all.forEach(function (row, r) {
        var units = row.reduce(function (n, k) { return n + k.w; }, 0), x = 0;
        row.forEach(function (k) {
            var w = width * k.w / units;
            if (k.kind !== "gap")
                out.push({ kind: k.kind, label: k.label, upper: k.upper, alts: k.alts, digit: k.digit || "",
                           x: x, y: r * h, width: w, height: h });
            x += w;
        });
    });
    return out;
}

// The key nearest a touch, so the gaps beside "a" and "l" still type them.
// -1 only when there are no keys.
function keyAt(keys, x, y) {
    var best = -1, dist = Infinity;
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        var dx = Math.max(k.x - x, 0, x - (k.x + k.width));
        var dy = Math.max(k.y - y, 0, y - (k.y + k.height));
        // A row above or below is never nearer than a key in the finger's row.
        var d = dx * dx + dy * dy * 100;
        if (d < dist) { dist = d; best = i; }
    }
    return best;
}

// A held key's choices, w wide each, between `edge` and width - edge: the first
// of them under the finger, at x, and the others around it in their order.
function fan(alts, x, w, width, edge) {
    var all = alts.split("");
    var left = Math.max(edge, Math.min(width - edge - w * all.length, x - w / 2));
    var at = Math.max(0, Math.min(all.length - 1, Math.floor((x - left) / w)));
    all.splice(at, 0, all.shift());
    return { chars: all, x: left, at: at };
}

// text-input-v3 content purposes that change the keyboard.
// A terminal drawn by Qt, which has no word for one, asks with the hints Latin
// and multi-line (0x100, 0x200: Qt.ImhLatinOnly | Qt.ImhMultiLine) instead.
function purposeName(n, hint) {
    if ((n || 0) === 0 && (hint & 0x300) === 0x300) return "terminal";
    return n === 2 || n === 3 || n === 9 ? "digits" : n === 4 ? "phone" : n === 5 ? "url" : n === 6 ? "email"
         : n === 8 ? "password" : n === 13 ? "terminal" : "text";
}
// Whether what is typed may be shown: not in a password or PIN field, nor one
// hinted hidden (0x40) or sensitive (0x80).
function isSecret(hint, purpose) { return purpose === 8 || purpose === 9 || (hint & 0xC0) !== 0; }
function startPage(purpose) { return purpose === "digits" || purpose === "phone" ? "pad" : "letters"; }

// What goes with a key that is no character: Ctrl and Alt as chosen, and Shift
// for Tab and the arrows (back a field, a selection), for Enter in a terminal
// only. Backspace and space have no use for one still up from the word before.
function mods(name, sticky, shift, terminal) {
    var takes = /^(Tab|Left|Right|Up|Down)$/.test(name) || name === "Return" && terminal;
    return shift !== "" && takes ? sticky.concat(["shift"]) : sticky;
}

if (typeof module !== "undefined")
    module.exports = { mods: mods, rows: rows, place: place, keyAt: keyAt, fan: fan, purposeName: purposeName,
                       isSecret: isSecret, startPage: startPage };
