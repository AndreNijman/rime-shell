// ─── notepad.js ──────────────────────────────────────────────────────────────
// Pure logic behind the notepad (NotepadState, windows/Notepad.qml and
// components/NotepadEditor.qml). Data in, data out: no file is read and no
// process is started here, so tests/notepad-test.js drives THIS file, the one
// the shell loads.
//
// ── The saved note ──────────────────────────────────────────────────────────
//
// One JSON file, written whole and atomically (NotepadState):
//
//     { "version": 1,
//       "note": { "text": "Shopping\n\uFFFC\nmilk", "objects": [ <object>… ] },
//       "view": { "x": 120, "y": 80, "w": 440, "h": 380, "mono": false, "wrap": true } }
//
// `text` is plain text. Each U+FFFC in it (the object replacement character,
// which is what Qt's text document itself puts where an inline object sits) is
// the next entry of `objects`, in order:
//
//     { "type": "image", "file": "<sha256>.png", "w": 800, "h": 600 }
//     { "type": "file",  "path": "/home/me/report.pdf", "name": "report.pdf" }
//
// A picture is a copy of its bytes in the notepad's own image directory, named
// by content, so the note keeps it when the original moves or the clipboard
// changes. A file is a reference to where it was: the notepad never copies an
// arbitrary file.
//
// Plain text plus an ordered object list was chosen over saving the editor's
// HTML. Qt writes its HTML for itself (every paragraph carries a style
// attribute, every run a font), it changes between Qt releases, and a stored
// note in that form could only be read back through the same editor. This one
// round-trips through two pure functions, toHtml and fromEditor, both tested.
// ─────────────────────────────────────────────────────────────────────────────

var OBJ = "\uFFFC";

// A single picture larger than this is refused, with the reason (the brief's
// 20 MB). A text file larger than this is not opened as text (1 MB).
var IMAGE_CAP = 20 * 1024 * 1024;
var TEXT_CAP = 1024 * 1024;

var IMAGE_EXTS = ["png", "jpg", "jpeg", "gif", "webp", "bmp"];

// A stored picture's name, and the only names garbage collection may delete.
var STORED_RE = /^[0-9a-f]{64}\.(png|jpg|jpeg|gif|webp|bmp)$/;

// ── Names and paths ─────────────────────────────────────────────────────────

function pad2(n) { return (n < 10 ? "0" : "") + n; }

// note-YYYY-MM-DD.txt, in local time.
function defaultFileName(date) {
    var d = date || new Date();
    return "note-" + d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate()) + ".txt";
}

// The Documents folder from ~/.config/user-dirs.dirs, else ~/Documents.
// xdg-user-dirs writes `XDG_DOCUMENTS_DIR="$HOME/Documents"`.
function documentsDir(home, userDirsText) {
    var m = /^\s*XDG_DOCUMENTS_DIR\s*=\s*"([^"\n]*)"\s*$/m.exec(String(userDirsText || ""));
    if (m) {
        var v = m[1].replace(/^\$HOME(?=\/|$)/, home);
        if (v.charAt(0) === "/" && v.replace(/\/+$/, "") !== home.replace(/\/+$/, "")) return v.replace(/\/+$/, "");
    }
    return home.replace(/\/+$/, "") + "/Documents";
}

// What the user typed into the path field, made absolute: `~` is home, a
// relative name is inside `base` (the Documents folder).
function resolvePath(input, home, base) {
    var s = String(input || "").trim();
    if (s === "") return "";
    if (s === "~") return home;
    if (s.indexOf("~/") === 0) s = home.replace(/\/+$/, "") + s.slice(1);
    else if (s.charAt(0) !== "/") s = base.replace(/\/+$/, "") + "/" + s;
    // Collapse `//` and `/./`; `..` is left to the filesystem.
    s = s.replace(/\/\.(?=\/|$)/g, "").replace(/\/{2,}/g, "/");
    return s.length > 1 ? s.replace(/\/+$/, "") : s;
}

function dirName(p) {
    var i = String(p).lastIndexOf("/");
    return i <= 0 ? "/" : p.slice(0, i);
}

function baseName(p) {
    var s = String(p).replace(/\/+$/, "");
    return s.slice(s.lastIndexOf("/") + 1);
}

// A home-relative path for the status line: /home/me/Documents/a.txt -> ~/Documents/a.txt.
function shortPath(p, home) {
    var h = String(home || "").replace(/\/+$/, "");
    if (h !== "" && (p === h || p.indexOf(h + "/") === 0)) return "~" + p.slice(h.length);
    return p;
}

// A local path as a file:// URL. Each segment is percent-encoded, so a
// folder named `notes #2` or `100%` loads as itself.
function fileUrl(p) {
    return "file://" + String(p).split("/").map(encodeURIComponent).join("/");
}

function extOf(name) {
    var b = baseName(name);
    var i = b.lastIndexOf(".");
    return i > 0 ? b.slice(i + 1).toLowerCase() : "";
}

function isImageName(name) {
    return IMAGE_EXTS.indexOf(extOf(name)) >= 0;
}

// ── Decisions ───────────────────────────────────────────────────────────────

// The helper's `probe` answer: "missing", "dir", "file <bytes> <binary 0|1>".
function parseProbe(line) {
    var p = String(line || "").trim().split(/\s+/);
    if (p[0] === "dir") return { exists: true, dir: true, size: 0, binary: false };
    if (p[0] === "file" && p.length >= 3 && /^\d+$/.test(p[1]))
        return { exists: true, dir: false, size: Number(p[1]), binary: p[2] === "1" };
    return { exists: false, dir: false, size: 0, binary: false };
}

// Open file: what to do with `path`, given its probe.
//   { action: "text" }   load it into the pad
//   { action: "image" }  put the picture in at the cursor
//   { action: "refuse", reason }
function openDecision(path, probe) {
    if (!probe.exists) return { action: "refuse", reason: "There is no file at " + baseName(path) + "." };
    if (probe.dir) return { action: "refuse", reason: baseName(path) + " is a folder." };
    if (isImageName(path)) {
        if (probe.size > IMAGE_CAP)
            return { action: "refuse", reason: "That picture is " + sizeText(probe.size) + ". The limit is 20 MB." };
        return { action: "image" };
    }
    if (probe.binary) return { action: "refuse", reason: baseName(path) + " is not a text file." };
    if (probe.size > TEXT_CAP)
        return { action: "refuse", reason: baseName(path) + " is " + sizeText(probe.size) + ". The notepad opens text files up to 1 MB." };
    return { action: "text" };
}

// Open file replaces the pad's text. Ask first when that would lose words
// that are not in a file anywhere.
function openNeedsConfirm(noteEmpty, savedSinceEdit) {
    return !noteEmpty && !savedSinceEdit;
}

// Save to file: { action: "write" | "confirm" | "refuse", reason }.
function saveDecision(path, probe) {
    if (path === "") return { action: "refuse", reason: "Type a file name." };
    if (probe.dir) return { action: "refuse", reason: baseName(path) + " is a folder." };
    if (probe.exists) return { action: "confirm", reason: baseName(path) + " already exists. Replace it?" };
    return { action: "write" };
}

// A picture from any source: under the cap, or refused with its size.
function imageCheck(bytes) {
    if (bytes > IMAGE_CAP) return { ok: false, reason: "That picture is " + sizeText(bytes) + ". The limit is 20 MB." };
    return { ok: true, reason: "" };
}

function sizeText(bytes) {
    if (bytes >= 1024 * 1024) return (Math.round(bytes / (1024 * 1024) * 10) / 10) + " MB";
    if (bytes >= 1024) return Math.round(bytes / 1024) + " KB";
    return bytes + " bytes";
}

// ── The clipboard ───────────────────────────────────────────────────────────

// What a paste is, from `wl-paste --list-types`. Files win (a file manager
// offers a uri-list and the path as text), then a picture (a browser's "Copy
// image" offers PNG and an <img> as HTML), then text. HTML is never taken: a
// paste must not bring foreign styling.
function pasteKind(types) {
    var t = (Array.isArray(types) ? types : String(types || "").split("\n"))
        .map(function (s) { return String(s).trim(); }).filter(function (s) { return s !== ""; });
    if (t.indexOf("text/uri-list") >= 0) return { kind: "files", mime: "text/uri-list" };
    var order = ["image/png", "image/jpeg", "image/webp", "image/gif", "image/bmp"];
    for (var i = 0; i < order.length; i++)
        if (t.indexOf(order[i]) >= 0) return { kind: "image", mime: order[i] };
    return { kind: "text", mime: "" };
}

// Local paths from a text/uri-list. Comments and non-file URIs are dropped.
function parseUriList(text) {
    var out = [];
    String(text || "").split(/\r?\n/).forEach(function (line) {
        var l = line.trim();
        if (l === "" || l.charAt(0) === "#") return;
        var m = /^file:\/\/(localhost)?(\/.*)$/.exec(l);
        if (!m) return;
        try { out.push(decodeURIComponent(m[2])); } catch (e) { /* not valid percent-encoding */ }
    });
    return out;
}

// Pasted or dropped text, made safe to insert: Windows line ends become \n,
// and an object character is removed (it would read as a picture that is not
// there).
function cleanText(s) {
    return String(s || "").replace(/\r\n?/g, "\n").replace(/\uFFFC/g, "");
}

// ── The document ────────────────────────────────────────────────────────────

function escapeHtml(s) {
    return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

var P_OPEN = '<p style="margin:0; white-space:pre-wrap;">';
var P_EMPTY = '<p style="-qt-paragraph-type:empty; margin:0; white-space:pre-wrap;"><br /></p>';

// HTML for text that holds no object, as paragraphs (one per line). Qt keeps
// a line as its own block, so typing in a long note lays out one line, not
// the whole note. An empty line needs Qt's own empty-paragraph marker; a bare
// <p></p> is dropped by its importer (measured).
function textHtml(text) {
    return String(text).split("\n").map(function (line) {
        return line === "" ? P_EMPTY : P_OPEN + escapeHtml(line) + "</p>";
    }).join("");
}

// HTML to INSERT at the cursor. One line goes in inline (a paragraph would
// split the line the cursor is on); several go in as paragraphs, which Qt
// merges into the lines around the cursor.
function insertHtml(text) {
    var t = cleanText(text);
    if (t.indexOf("\n") < 0) return '<span style="white-space:pre-wrap;">' + escapeHtml(t) + "</span>";
    return textHtml(t);
}

// The whole document for a model. `objectTag(obj, index)` returns the HTML
// for one object (the editor's placeholder); an object it returns "" for is
// left out.
function toHtml(model, objectTag) {
    var text = String(model.text || "");
    var objs = model.objects || [];
    var k = 0;
    var lines = text.split("\n");
    var body = lines.map(function (line) {
        if (line === "") return P_EMPTY;
        var parts = line.split(OBJ);
        var html = escapeHtml(parts[0]);
        for (var i = 1; i < parts.length; i++) {
            var o = objs[k];
            html += (o ? objectTag(o, k) : "") + escapeHtml(parts[i]);
            k++;
        }
        return P_OPEN + html + "</p>";
    }).join("");
    return "<html><head><style>p { margin: 0; white-space: pre-wrap; }</style></head><body>" + body + "</body></html>";
}

// The object ids in the editor's HTML, in document order. Placeholders carry
// their id in the query of their source (`…/notepad-slot.png?o=12`); Qt writes
// the source back unchanged.
function objectIds(html) {
    var out = [];
    var re = /<img\b[^>]*\bsrc="[^"?]*\?o=(\d+)"/g;
    var m;
    while ((m = re.exec(String(html || ""))) !== null) out.push(Number(m[1]));
    return out;
}

// The model for what the editor holds. `plain` is TextEdit.getText(0, length):
// paragraphs end in U+2029, line breaks are U+2028, each object is U+FFFC.
// `ids` is objectIds(TextEdit.text); `registry[id]` is the object. An object
// character with no matching id (Qt and this file disagreeing about the
// count) is dropped rather than paired with the wrong object.
function fromEditor(plain, ids, registry) {
    var s = String(plain || "").replace(/[\u2028\u2029]/g, "\n").replace(/\u00A0/g, " ");
    var text = "";
    var objects = [];
    var k = 0;
    for (var i = 0; i < s.length; i++) {
        var c = s.charAt(i);
        if (c !== OBJ) { text += c; continue; }
        var id = ids[k++];
        var o = id === undefined ? null : registry[id];
        if (!o) continue;
        objects.push(cleanObject(o));
        text += OBJ;
    }
    return { text: text, objects: objects };
}

function cleanObject(o) {
    if (o.type === "image")
        return { type: "image", file: String(o.file), w: Math.max(1, Math.round(o.w || 1)), h: Math.max(1, Math.round(o.h || 1)) };
    return { type: "file", path: String(o.path), name: String(o.name || baseName(o.path)) };
}

function validObject(o) {
    if (!o || typeof o !== "object") return false;
    if (o.type === "image") return typeof o.file === "string" && STORED_RE.test(o.file);
    if (o.type === "file") return typeof o.path === "string" && o.path.charAt(0) === "/";
    return false;
}

// Characters and lines, for the footer. An object counts as neither.
function counts(model) {
    var t = String(model.text || "");
    var chars = t.replace(/\uFFFC/g, "").replace(/\n/g, "").length;
    var lines = t === "" ? 0 : t.split("\n").length;
    return { chars: chars, lines: lines, objects: (t.match(/\uFFFC/g) || []).length };
}

function isEmpty(model) {
    return String(model.text || "") === "";
}

// Text for Save to file and Copy: pictures are left out, a file is its path.
function exportText(model) {
    var t = String(model.text || "");
    var objs = model.objects || [];
    var k = 0;
    return t.replace(/\uFFFC/g, function () {
        var o = objs[k++];
        return o && o.type === "file" ? o.path : "";
    });
}

// ── State file ──────────────────────────────────────────────────────────────

function defaultView() {
    return { x: -1, y: -1, w: 0, h: 0, mono: false, wrap: true };
}

function emptyState() {
    return { version: 1, note: { text: "", objects: [] }, view: defaultView() };
}

// Whatever is on disk, made safe to use. A file that does not parse gives an
// empty state; NotepadState keeps a copy of it before anything is written over
// it (`corrupt`), because the alternative is losing a note to one bad byte.
function parseState(raw) {
    var st = emptyState();
    var s = String(raw || "").trim();
    if (s === "") return { state: st, corrupt: false };
    var d;
    try { d = JSON.parse(s); } catch (e) { return { state: st, corrupt: true }; }
    if (!d || typeof d !== "object") return { state: st, corrupt: true };
    var n = d.note && typeof d.note === "object" ? d.note : {};
    var text = typeof n.text === "string" ? n.text.replace(/\r\n?/g, "\n") : "";
    var raws = Array.isArray(n.objects) ? n.objects : [];
    // Pair each object character with its object; drop the ones that are not
    // valid, together with their character.
    var out = "";
    var objects = [];
    var k = 0;
    for (var i = 0; i < text.length; i++) {
        var c = text.charAt(i);
        if (c !== OBJ) { out += c; continue; }
        var o = raws[k++];
        if (validObject(o)) { objects.push(cleanObject(o)); out += OBJ; }
    }
    st.note = { text: out, objects: objects };
    var v = d.view && typeof d.view === "object" ? d.view : {};
    var num = function (x, dflt) { return typeof x === "number" && isFinite(x) ? Math.round(x) : dflt; };
    st.view = {
        x: num(v.x, -1), y: num(v.y, -1), w: num(v.w, 0), h: num(v.h, 0),
        mono: v.mono === true, wrap: v.wrap !== false
    };
    return { state: st, corrupt: false };
}

function serializeState(st) {
    return JSON.stringify({ version: 1, note: st.note, view: st.view }) + "\n";
}

// ── Stored pictures ─────────────────────────────────────────────────────────

// Which stored files to delete: names in the image directory that look like
// a stored picture and that no object refers to. Anything else in the
// directory (a temporary file mid-paste, something the user put there) is
// never chosen.
function gcVictims(stored, objects) {
    var keep = {};
    (objects || []).forEach(function (o) { if (o && o.type === "image") keep[o.file] = true; });
    return (stored || []).filter(function (n) { return STORED_RE.test(n) && !keep[n]; });
}

// The helper's `store` and `paste` answers: "image <name> <bytes>",
// "big <bytes>", "missing", "error".
function parseStored(line) {
    var p = String(line || "").trim().split(/\s+/);
    if (p[0] === "image" && STORED_RE.test(p[1] || "")) return { ok: true, file: p[1], reason: "" };
    if (p[0] === "big" && /^\d+$/.test(p[1] || "")) return { ok: false, file: "", reason: imageCheck(Number(p[1])).reason };
    if (p[0] === "missing") return { ok: false, file: "", reason: "That file is gone." };
    return { ok: false, file: "", reason: "The picture could not be stored." };
}

// ── Geometry ────────────────────────────────────────────────────────────────

// The pad's place on its screen. `r` is the saved {x, y, w, h} (x < 0 or
// w <= 0: never placed), `area` the screen's {w, h}, `min` the smallest pad
// {w, h}. The pad is shrunk to fit a smaller screen, never below `min` unless
// the screen itself is smaller, and moved so all of it is on the screen.
function clampRect(r, area, min, margin) {
    var m = margin || 0;
    var aw = Math.max(1, area.w), ah = Math.max(1, area.h);
    var maxW = Math.max(1, aw - 2 * m), maxH = Math.max(1, ah - 2 * m);
    var w, h, x, y;
    if (!(r.w > 0 && r.h > 0) || r.x < 0 || r.y < 0) {
        w = Math.min(maxW, Math.max(min.w, Math.round(aw * 0.32)));
        h = Math.min(maxH, Math.max(min.h, Math.round(ah * 0.5)));
        x = Math.round(aw - w - Math.max(m, aw * 0.06));
        y = Math.round((ah - h) / 2);
    } else {
        w = Math.min(maxW, Math.max(Math.min(min.w, maxW), r.w));
        h = Math.min(maxH, Math.max(Math.min(min.h, maxH), r.h));
        x = r.x; y = r.y;
    }
    x = Math.max(m, Math.min(x, aw - m - w));
    y = Math.max(m, Math.min(y, ah - m - h));
    return { x: Math.round(x), y: Math.round(y), w: Math.round(w), h: Math.round(h) };
}

// A resize from one edge or corner. `edges` is {l, r, t, b}; dx/dy are the
// pointer's travel since the press; `start` is the rectangle at the press.
// The opposite edge stays where it was.
function resizeRect(start, edges, dx, dy, area, min) {
    var x = start.x, y = start.y, w = start.w, h = start.h;
    if (edges.r) w = Math.max(min.w, Math.min(start.w + dx, area.w - start.x));
    if (edges.b) h = Math.max(min.h, Math.min(start.h + dy, area.h - start.y));
    if (edges.l) {
        var nx = Math.max(0, Math.min(start.x + dx, start.x + start.w - min.w));
        w = start.x + start.w - nx; x = nx;
    }
    if (edges.t) {
        var ny = Math.max(0, Math.min(start.y + dy, start.y + start.h - min.h));
        h = start.y + start.h - ny; y = ny;
    }
    return { x: Math.round(x), y: Math.round(y), w: Math.round(w), h: Math.round(h) };
}

// A picture's size in the pad: its own size, or narrower to fit `maxW`.
function displaySize(w, h, maxW) {
    var W = Math.max(1, w), H = Math.max(1, h);
    if (W <= maxW) return { w: Math.round(W), h: Math.round(H) };
    return { w: Math.round(maxW), h: Math.max(1, Math.round(H * maxW / W)) };
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        OBJ: OBJ, IMAGE_CAP: IMAGE_CAP, TEXT_CAP: TEXT_CAP, STORED_RE: STORED_RE,
        defaultFileName: defaultFileName, documentsDir: documentsDir, resolvePath: resolvePath,
        dirName: dirName, baseName: baseName, fileUrl: fileUrl, shortPath: shortPath, extOf: extOf, isImageName: isImageName,
        parseProbe: parseProbe, openDecision: openDecision, openNeedsConfirm: openNeedsConfirm,
        saveDecision: saveDecision, imageCheck: imageCheck, sizeText: sizeText,
        pasteKind: pasteKind, parseUriList: parseUriList, cleanText: cleanText,
        escapeHtml: escapeHtml, textHtml: textHtml, insertHtml: insertHtml, toHtml: toHtml,
        objectIds: objectIds, fromEditor: fromEditor, counts: counts, isEmpty: isEmpty,
        exportText: exportText, emptyState: emptyState, defaultView: defaultView,
        parseState: parseState, serializeState: serializeState, gcVictims: gcVictims,
        parseStored: parseStored, clampRect: clampRect, resizeRect: resizeRect, displaySize: displaySize
    };
}
