// ─── lists.js ────────────────────────────────────────────────────────────────
// How long lists are made short enough for a phone: notifications by app, and
// apps by letter. Plain functions, asked by node too (tests/mobile-logic-test.js).
// ─────────────────────────────────────────────────────────────────────────────

// notes: [{ app, name, quiet }], the newest first. One group an app, the app with
// the newest first; those that asked for no attention are apart. `at` are places
// in `notes`.
function byApp(notes) {
    var groups = [], quiet = [], seen = {};
    for (var i = 0; i < notes.length; i++) {
        var n = notes[i], key = "app:" + (n.app || "").toLowerCase();
        if (n.quiet) { quiet.push(i); continue; }
        if (seen[key] === undefined) { seen[key] = groups.length; groups.push({ key: key, name: n.name, at: [] }); }
        groups[seen[key]].at.push(i);
    }
    return { groups: groups, quiet: quiet };
}

// The letter an app is found under: Élan under E, 2048 and the like under #.
function letterOf(name) {
    var c = (name || "").trim().normalize("NFD").charAt(0).toUpperCase();
    return c.toLowerCase() !== c ? c : "#";
}

// names, in the order they are shown: each letter once, with its first place.
function letters(names) {
    var out = [];
    for (var i = 0; i < names.length; i++) {
        var c = letterOf(names[i]);
        if (out.every(function (l) { return l.letter !== c; })) out.push({ letter: c, at: i });
    }
    return out;
}

// Which of `count` is under a finger this far down (0 .. 1); past an end is the end.
function under(down, count) {
    return Math.max(0, Math.min(count - 1, Math.floor(down * count)));
}

if (typeof module !== "undefined")
    module.exports = { byApp: byApp, letterOf: letterOf, letters: letters, under: under };
