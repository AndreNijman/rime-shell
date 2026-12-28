// ─── homelayout.js ───────────────────────────────────────────────────────────
// Where things are on the home screen, and what moving one does. Plain functions,
// asked by node too (tests/mobile-logic-test.js).
//
//   { dock: [item | null, x4], cells: [{ c, r, item }] }
//   item: { id }, a desktop entry's, or { name, apps: [id, ...] }, a folder
//
// c counts from the left. r counts from the bottom, where the thumb is, so a
// screen with more rows has them at the top. A place is { dock: i } or { c, r }.
// No function changes the layout it is given.
// ─────────────────────────────────────────────────────────────────────────────

var COLUMNS = 4, ROWS = 5, DOCK = 4;

// What a new phone starts with, each the first installed app that fits.
var DOCK_FIRST = [/dialer|calls|\bphone/i, /chatty|messages|messag|sms/i, /firefox|browser|chrom|epiphany/i, /camera|snapshot|megapixels/i];
// Never put there by itself: tools that come with others, and what runs in a terminal.
var NOT_FIRST = /gammastep|redshift|n?vim|h?top\b|btop|qt[56]ct|kvantum|blueman|pavucontrol|foot-?(server|client)|xterm|uuctl|nixos/i;
var CELLS_FIRST = [/whatsapp|whatsie|zapzap/i, /rime.*settings|settings|control/i, /computers/i, /console|terminal|foot/i, /photo|gallery|loupe|image/i,
                   /maps|comaps/i, /calendar/i, /clocks?\b/i, /music|gapless|spotify/i, /files|nautilus/i, /mail|geary/i, /weather/i];

// One job, several apps that do it, Rime's own first. A layout that asks for one by its
// job, or for one that has since been replaced, gets the first of these that is installed.
var JOBS = [
    { called: /^(clocks?|alarms?)$/,             ids: ["org.rimeos.Clock", "org.gnome.clocks"] },
    { called: /^(phone|calls|dialler|dialer)$/,  ids: ["org.rimeos.Phone", "org.gnome.Calls"] },
    { called: /^(messages|messaging|sms)$/,      ids: ["org.rimeos.Messages", "sm.puri.Chatty"] },
    { called: /^(browser|web|internet)$/,        ids: ["firefox", "org.mozilla.firefox", "org.gnome.Epiphany"] },
    { called: /^camera$/,                        ids: ["org.rimeos.Camera", "org.gnome.Snapshot"] },
    { called: /^calendar$/,                      ids: ["org.rimeos.Calendar", "org.gnome.Calendar"] },
];
// The id of what `text` (a name or an id) asks for, among the installed ids; null: not here.
function known(text, installed) {
    var t = text.toLowerCase(), job = JOBS.filter(function (j) { return j.called.test(t) || j.ids.indexOf(text) >= 0; })[0];
    if (job) return job.ids.filter(function (id) { return installed.indexOf(id) >= 0; })[0] || null;
    // By the last part of its id: "Some Bank" is rime-web-some-bank. Only if one alone fits.
    var bare = t.replace(/[^a-z0-9]/g, "");
    var fit = bare.length < 3 ? [] : installed.filter(function (id) { return id.toLowerCase().replace(/^rime-web-|^.*\./, "").replace(/[^a-z0-9]/g, "") === bare; });
    return fit.length === 1 ? fit[0] : null;
}

function copy(l) { return JSON.parse(JSON.stringify(l)); }

// Row by row from the bottom, each from the thumb's side.
function byReach() {
    var out = [];
    for (var r = 0; r < ROWS; r++) for (var c = COLUMNS - 1; c >= 0; c--) out.push({ c: c, r: r });
    return out;
}

// Where the stack of cards goes (HomeStack.qml), between the icons and never over
// one: the lowest two free rows; where there are none, the highest two rows free
// but for one side. r is the lower of the two. null: it isn't shown.
function stackAt(cells) {
    function free(c, r) { return !cells.some(function (x) { return x.c === c && x.r === r; }); }
    function band(c, r, n) { for (var i = c; i < c + n; i++) if (!free(i, r) || !free(i, r + 1)) return false; return true; }
    for (var r = 0; r < ROWS - 1; r++) if (band(0, r, COLUMNS)) return { c: 0, r: r, wide: COLUMNS };
    for (r = ROWS - 2; r >= 0; r--) for (var c = 0; c < 2; c++) if (band(c, r, COLUMNS - 1)) return { c: c, r: r, wide: COLUMNS - 1 };
    return null;
}

// apps: [{ id, name, terminal }], in the order they are listed.
function defaults(apps) {
    var left = apps.filter(function (a) { return !a.terminal && !NOT_FIRST.test(a.id); });
    function take(re) {
        for (var i = 0; i < left.length; i++)
            if (re.test(left[i].id) || re.test(left[i].name)) return { id: left.splice(i, 1)[0].id };
        return null;
    }
    var dock = DOCK_FIRST.map(take), cells = CELLS_FIRST.map(take).filter(function (x) { return x; });
    for (var i = 0; i < DOCK; i++) if (!dock[i] && left.length) dock[i] = { id: left.shift().id };
    while (cells.length < 8 && left.length) cells.push({ id: left.shift().id });
    // Hardly anything installed: what there is goes where the thumb is.
    if (!dock.some(function (x) { return x; })) for (i = 0; i < DOCK && cells.length; i++) dock[i] = cells.shift();
    var at = byReach();
    return { dock: dock, cells: cells.slice(0, 8).map(function (it, k) { return { c: at[k].c, r: at[k].r, item: it }; }) };
}

// Kept from a time when hardly anything was installed: nothing in the dock and next
// to nothing over it, on a phone that has plenty by now. Nobody made it so.
// seen(id): installed. count: how many apps are.
function bare(l, seen, count) {
    function there(it) { return !!it && (it.apps ? it.apps.some(seen) : seen(it.id)); }
    return count >= 8 && !l.dock.some(there) && l.cells.filter(function (x) { return there(x.item); }).length <= 2;
}

// The file, as a person would write one. Rows count from the top there, and an
// app is its desktop entry's id or its name.
//   { "columns": 4, "rows": 5, "dock": ["Phone", ...],
//     "items": [{ "row": 1, "col": 1, "app": "Clock" }, { "row": 5, "col": 4, "folder": "Money", "apps": [...] }] }
// Whatever is not that is left out; null if nothing of it is.
function fromFile(o) {
    function item(x) {
        if (typeof x === "string" && x) return { id: x };
        if (!x || typeof x !== "object") return null;
        if (typeof x.app === "string" && x.app) return { id: x.app };
        var apps = Array.isArray(x.apps) ? x.apps.filter(function (a) { return typeof a === "string" && a; }) : [];
        return apps.length > 1 ? { name: String(x.folder || ""), apps: apps } : apps.length ? { id: apps[0] } : null;
    }
    if (!o || !Array.isArray(o.items)) return null;
    var out = { dock: [], cells: [] }, dock = Array.isArray(o.dock) ? o.dock : [];
    for (var i = 0; i < DOCK; i++) out.dock.push(item(dock[i]));
    o.items.forEach(function (x) {
        var it = item(x), at = it && { c: x.col - 1, r: ROWS - x.row };
        if (it && at.c >= 0 && at.c < COLUMNS && at.r >= 0 && at.r < ROWS && at.c % 1 === 0 && at.r % 1 === 0 && !get(out, at)) _put(out, at, it);
    });
    return out;
}
function toFile(l) {
    function item(it) { return it.apps ? { folder: it.name, apps: it.apps } : { app: it.id }; }
    return { columns: COLUMNS, rows: ROWS,
             items: l.cells.map(function (x) { return Object.assign({ row: ROWS - x.r, col: x.c + 1 }, item(x.item)); })
                           .sort(function (a, b) { return a.row - b.row || a.col - b.col; }),
             dock: l.dock.map(function (it) { return !it ? null : it.apps ? item(it) : it.id; }) };
}
// Names turned into ids, where idOf knows them; it answers null for the others.
function resolve(l, idOf) {
    function item(x) { return !x ? null : x.apps ? { name: x.name, apps: x.apps.map(function (a) { return idOf(a) || a; }) } : { id: idOf(x.id) || x.id }; }
    return { dock: l.dock.map(item), cells: l.cells.map(function (x) { return { c: x.c, r: x.r, item: item(x.item) }; }) };
}

function get(l, at) {
    if (at.dock !== undefined) return l.dock[at.dock] || null;
    for (var i = 0; i < l.cells.length; i++) if (l.cells[i].c === at.c && l.cells[i].r === at.r) return l.cells[i].item;
    return null;
}
function _put(l, at, item) {
    if (at.dock !== undefined) { l.dock[at.dock] = item; return; }
    l.cells = l.cells.filter(function (x) { return x.c !== at.c || x.r !== at.r; });
    if (item) l.cells.push({ c: at.c, r: at.r, item: item });
}
function same(a, b) { return a.dock === b.dock && a.c === b.c && a.r === b.r; }

// Carried from one place and let go over another. Free: it moves. An app on an app
// or a folder: they are in one folder. Anything else: they change places.
function move(l, from, to) {
    var it = get(l, from), there = get(l, to);
    if (!it || same(from, to)) return l;
    var out = copy(l);
    _put(out, from, null);
    if (!there) _put(out, to, it);
    else if (it.id && to.dock === undefined) _put(out, to, there.apps ? { name: there.name, apps: there.apps.concat([it.id]) } : { name: "", apps: [there.id, it.id] });
    else { _put(out, to, it); _put(out, from, there); }
    return out;
}

function has(l, id) {
    function is(x) { return x && (x.id === id || x.apps && x.apps.indexOf(id) >= 0); }
    return l.dock.some(is) || l.cells.some(function (x) { return is(x.item); });
}
// To the free place nearest the thumb; a full screen stays as it is.
function add(l, id) {
    if (has(l, id)) return l;
    var out = copy(l), free = byReach().filter(function (at) { return !get(l, at); })[0];
    if (free) _put(out, free, { id: id });
    return free ? out : l;
}
// Out of wherever it is. A folder with one app left is that app.
function remove(l, id) {
    function without(x) {
        if (!x || x.id === id) return null;
        if (!x.apps) return x;
        var apps = x.apps.filter(function (a) { return a !== id; });
        return apps.length > 1 ? { name: x.name, apps: apps } : { id: apps[0] };
    }
    var out = copy(l);
    out.dock = out.dock.map(without);
    out.cells = out.cells.map(function (x) { return { c: x.c, r: x.r, item: without(x.item) }; }).filter(function (x) { return x.item; });
    return out;
}
function rename(l, at, name) {
    var out = copy(l), it = get(out, at);
    if (it && it.apps) it.name = name;
    return out;
}

if (typeof module !== "undefined")
    module.exports = { known: known, COLUMNS: COLUMNS, ROWS: ROWS, stackAt: stackAt, bare: bare, defaults: defaults, fromFile: fromFile, toFile: toFile, resolve: resolve, get: get, move: move, add: add, has: has, remove: remove, rename: rename };
