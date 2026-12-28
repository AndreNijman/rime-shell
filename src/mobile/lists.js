// ─── lists.js ────────────────────────────────────────────────────────────────
// How long lists are made short enough for a phone: notifications by app, and
// apps by letter. Plain functions, asked by node too (tests/mobile-logic-test.js).
// ─────────────────────────────────────────────────────────────────────────────

// notes: [{ app, name, quiet, asks }], the newest first. One group an app, the app
// with the newest first; those that asked for no attention are apart, and one that
// waits for an answer (`asks`) comes before all others, in its app's group and with
// its app. `at` are places in `notes`.
function byApp(notes) {
    var groups = [], quiet = [], seen = {}, order = notes.map(function (n, i) { return i; });
    order = order.filter(function (i) { return notes[i].asks; }).concat(order.filter(function (i) { return !notes[i].asks; }));
    for (var j = 0; j < order.length; j++) {
        var i = order[j], n = notes[i], key = "app:" + (n.app || "").toLowerCase();
        if (n.quiet) { quiet.push(i); continue; }
        if (seen[key] === undefined) { seen[key] = groups.length; groups.push({ key: key, name: n.name, at: [] }); }
        groups[seen[key]].at.push(i);
    }
    return { groups: groups, quiet: quiet };
}

// The titles of one app's notifications as one: the title they share, "6 runs
// failed" for "Run 1 failed", "Run 2 failed" ..., and "6 updates" for the rest.
function sumUp(titles) {
    var n = titles.length;
    if (titles.every(function (t) { return t === titles[0]; })) return titles[0] || "";
    var kinds = titles.map(function (t) { var m = /^([A-Za-z]+) #?\d+ ([a-z]+ed|done)$/.exec(t.trim()); return m ? m[1].toLowerCase() + "s " + m[2] : ""; });
    return kinds[0] !== "" && kinds.every(function (k) { return k === kinds[0]; }) ? n + " " + kinds[0] : n + " updates";
}

// Which of the buttons is the one meant: the only thing that says yes. -1 where none or several do.
function mainOf(labels) {
    var yes = [];
    labels.forEach(function (l, i) { if (/^(allow|accept|approve|answer|yes|ok|confirm)\b/i.test(l.trim())) yes.push(i); });
    return yes.length === 1 ? yes[0] : -1;
}

// Whether each word typed is in one of these, its letters in a row.
function holds(texts, typed) {
    var plain = function (t) { return (t || "").toLowerCase().replace(/[^\p{L}\p{N} ]/gu, ""); };       // wifi finds Wi-Fi
    var all = texts.map(plain);
    return plain(typed).split(/\s+/).every(function (w) { return all.some(function (t) { return t.indexOf(w) >= 0; }); });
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

// Whether a desktop entry is an app on a phone. Not what only makes sense at a
// desk: a program for a terminal, and the night light's own tray program, which
// the shell runs itself.
function onPhone(e) {
    return !e.noDisplay && !e.runInTerminal && !!e.name && e.id !== "gammastep" && e.id !== "gammastep-indicator";
}

// The four apps in the row over the list: the ones used most, made up to four from
// the dock. `was` itself if they are the same four, so that nothing is laid out again.
function likely(used, dock, was) {
    var out = [];
    used.concat(dock).forEach(function (e) { if (e && out.length < 4 && out.indexOf(e) < 0) out.push(e); });
    return out.length === was.length && out.every(function (e, i) { return e === was[i]; }) ? was : out;
}

if (typeof module !== "undefined")
    module.exports = { byApp: byApp, sumUp: sumUp, mainOf: mainOf, letterOf: letterOf, letters: letters, under: under, holds: holds, likely: likely, onPhone: onPhone };
