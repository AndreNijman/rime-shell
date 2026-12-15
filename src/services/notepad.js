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
// Open of a saved notepad page: every picture in it together, and the page
// without its pictures (the text, escaped, and the markup around it).
var IMPORT_CAP = 100 * 1024 * 1024;
var PAGE_TEXT_CAP = 4 * 1024 * 1024;
// The largest page Open reads at all, checked from its size before a byte of
// it is read: every picture's base64 at the total cap, and the text.
var PAGE_FILE_CAP = Math.floor((IMPORT_CAP + 2) / 3) * 4 + PAGE_TEXT_CAP;
// Pictures in one note, by paste, drop or Open. Each is an overlay and a
// placeholder the editor lays out; past a few hundred the pad stops keeping
// up, and an imported page with tens of thousands would wedge it.
var PICTURE_CAP = 200;
// A picture's width or height, in pixels, as stored and as laid out. A
// declared 1x999999 placeholder is laid out at that height on every open.
var MAX_DIM = 16384;
// The state file's format. A newer one is never read as this one.
var STATE_VERSION = 1;

var IMAGE_EXTS = ["png", "jpg", "jpeg", "gif", "webp", "bmp"];

// A stored picture's name, and the only names garbage collection may delete.
var STORED_RE = /^[0-9a-f]{64}\.(png|jpg|jpeg|gif|webp|bmp)$/;

// ── Names and paths ─────────────────────────────────────────────────────────

function pad2(n) { return (n < 10 ? "0" : "") + n; }

// note-YYYY-MM-DD.txt (or .html), in local time.
function defaultFileName(date, ext) {
    var d = date || new Date();
    return "note-" + d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate()) + "." + (ext || "txt");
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

function isPageName(name) {
    var e = extOf(name);
    return e === "html" || e === "htm";
}

// ── Decisions ───────────────────────────────────────────────────────────────

// The helper's `probe` answer: "missing", "dir", "special" (a FIFO, a
// device, a socket), "unreadable", "file <bytes> <binary 0|1>".
function parseProbe(text) {
    var lines = String(text || "").split("\n");
    var p = lines[0].trim().split(/\s+/);
    var r = { exists: false, dir: false, special: false, unreadable: false, size: 0, binary: false,
              link: "", foreignLink: false };
    // A second line when the name is a symlink: `link <1|0> <resolved path>`,
    // 0 when it is someone else's link in a sticky folder (/tmp), which Save
    // does not follow.
    var l = /^link ([01]) (.+)$/.exec(lines.length > 1 ? lines[1] : "");
    if (l) { r.link = l[2]; r.foreignLink = l[1] === "0"; }
    if (p[0] === "dir") { r.exists = true; r.dir = true; }
    else if (p[0] === "special") { r.exists = true; r.special = true; }
    else if (p[0] === "unreadable") { r.exists = true; r.unreadable = true; }
    else if (p[0] === "file" && p.length >= 3 && /^\d+$/.test(p[1])) {
        r.exists = true; r.size = Number(p[1]); r.binary = p[2] === "1";
    }
    return r;
}

// Open file: what to do with `path`, given its probe.
//   { action: "text" }   load it into the pad
//   { action: "image" }  put the picture in at the cursor
//   { action: "page" }   a .html file: a saved notepad page is read back with
//                        its pictures; any other one is text (the helper says
//                        which, and then openDecision(…, probe, true) decides)
//   { action: "refuse", reason }
function openDecision(path, probe, asText) {
    if (!probe.exists) return { action: "refuse", reason: "There is no file at " + baseName(path) + "." };
    if (probe.dir) return { action: "refuse", reason: baseName(path) + " is a folder." };
    if (probe.special) return { action: "refuse", reason: baseName(path) + " is not a regular file, so it cannot be opened." };
    if (probe.unreadable) return { action: "refuse", reason: baseName(path) + " cannot be read (no permission)." };
    if (isPageName(path) && !probe.binary && !asText) {
        if (probe.size > PAGE_FILE_CAP)
            return { action: "refuse", reason: baseName(path) + " is " + sizeText(probe.size) + ". The notepad opens pages up to " + sizeText(PAGE_FILE_CAP) + "." };
        return { action: "page" };
    }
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
    if (probe.special) return { action: "refuse", reason: baseName(path) + " is not a regular file." };
    if (probe.foreignLink)
        return { action: "refuse", reason: baseName(path) + " is a link that belongs to someone else in a shared folder. It is not followed." };
    if (probe.link !== "")
        return { action: "confirm", reason: baseName(path) + " is a link to " + probe.link + ". Replace " + probe.link + "?" };
    if (probe.exists) return { action: "confirm", reason: baseName(path) + " already exists. Replace it?" };
    return { action: "write" };
}

function hasPictures(model) {
    return (model.objects || []).some(function (o) { return o && o.type === "image"; });
}

// What Save writes for `path`: a page (.html, .htm) keeps the pictures; any
// other name is plain text, and a note with pictures loses them there, which
// the status line then says.
function saveFormat(path, model) {
    if (isPageName(path)) return { format: "page", dropsPictures: false };
    return { format: "text", dropsPictures: hasPictures(model) };
}

// The name Save offers: a page when there are pictures to keep.
function saveExt(model) {
    return hasPictures(model) ? "html" : "txt";
}

// The name Save offers, from the last one used (or the default): its
// extension follows the note, .html when there are pictures to keep and .txt
// when there are none. Any other extension the user chose stays.
function offerName(path, model) {
    var p = String(path || "");
    var e = extOf(p);
    var b = baseName(p);
    var stem = e === "" ? p : p.slice(0, p.length - e.length - 1);
    if (b === "") return p;
    if (hasPictures(model)) return e === "txt" || e === "" ? stem + ".html" : p;
    return isPageName(p) || e === "" ? stem + ".txt" : p;
}

// Whether a file now holds everything in the note, so Open may replace the
// note without asking. A file chip is written as its path, which reads back
// as text, not as a chip; a picture in a text file is not written at all.
function savedEverything(model, format) {
    var objs = model.objects || [];
    if (format === "page") return !objs.some(function (o) { return o && o.type === "file"; });
    return objs.length === 0;
}

// The helper's `save` answer: "ok <bytes>", "exists", "error <reason>".
function parseSaved(text) {
    var line = String(text || "").split("\n")[0];
    var m = /^ok (\d+)$/.exec(line);
    if (m) return { ok: true, exists: false, bytes: Number(m[1]), reason: "" };
    if (line === "exists") return { ok: false, exists: true, bytes: 0, reason: "" };
    // A state write that a later one overtook: `gen` is the generation the
    // file on disk carries.
    var sp = /^superseded(?: (\d+))?$/.exec(line);
    if (sp) return { ok: false, exists: false, superseded: true, gen: Number(sp[1] || 0), bytes: 0, reason: "" };
    var e = /^error ?(.*)$/.exec(line);
    return { ok: false, exists: false, bytes: 0, reason: e && e[1] !== "" ? e[1] : "The file could not be written." };
}

// A picture from any source: under the cap, or refused with its size.
// One more picture in a note that has `count`.
function pictureCapCheck(count) {
    if (count >= PICTURE_CAP) return { ok: false, reason: "A note holds up to " + PICTURE_CAP + " pictures." };
    return { ok: true, reason: "" };
}

function pictureCount(model) {
    return (model.objects || []).filter(function (o) { return o && o.type === "image"; }).length;
}

function clampDim(x) {
    var n = Math.round(Number(x));
    return isFinite(n) ? Math.min(MAX_DIM, Math.max(1, n)) : 1;
}

function imageCheck(bytes) {
    if (bytes > IMAGE_CAP) return { ok: false, reason: "That picture is " + sizeText(bytes) + ". The limit is 20 MB." };
    return { ok: true, reason: "" };
}

// Pasted text, by the helper's measure: more than TEXT_CAP is refused rather
// than laid out at once.
function pasteTextCheck(bytes) {
    if (bytes > TEXT_CAP) return { ok: false, reason: "That text is " + sizeText(bytes) + ". The notepad pastes up to 1 MB at a time." };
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
function fromEditor(plain, ids, registry, strays) {
    // Split on the object character rather than walk the text a character at
    // a time: a 200 KB note took 42 ms the old way, in the UI thread.
    // `strays`: ordinals (0-based, among the object characters) that are not
    // placeholders, such as a U+FFFC an input method committed. They are left
    // out and take no id.
    var parts = String(plain || "").replace(/[\u2028\u2029]/g, "\n").replace(/\u00A0/g, " ").split(OBJ);
    var text = parts[0];
    var objects = [];
    var skip = strays || {};
    var k = 0;
    for (var j = 1; j < parts.length; j++) {
        if (!skip[j - 1]) {
            var id = ids[k++];
            var o = id === undefined ? null : registry[id];
            if (o) { objects.push(cleanObject(o)); text += OBJ; }
        }
        text += parts[j];
    }
    return { text: text, objects: objects };
}

function cleanObject(o) {
    if (o.type === "image")
        return { type: "image", file: String(o.file), w: clampDim(o.w || 1), h: clampDim(o.h || 1) };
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

// ── A saved page (.html) ────────────────────────────────────────────────────
//
// Save of a note with pictures writes ONE self-contained HTML file, so it
// opens in any browser and can be sent on its own. The markup is fixed and
// written here; nothing in it runs and nothing in it points outside the file:
//
//     <!DOCTYPE html>
//     <html>
//     <head>
//     <meta charset="utf-8">
//     <meta name="generator" content="rime-notepad 1">
//     …a viewport, a <title>, one <style>…
//     </head>
//     <body>
//     <div class="note">Shopping list<img alt="Picture" width="800" height="600"
//     src="data:image/png;base64,iVBORw0…"
//     >milk</div>
//     </body>
//     </html>
//
// The text is HTML-escaped (& < > " ') inside a `white-space: pre-wrap` block,
// so line breaks and runs of spaces show as typed. A picture is its stored
// bytes as a data: URI, unchanged. The line breaks around `src=` are inside
// the tag, where they are only whitespace between attributes, so they show
// nowhere; they put each picture's data on a line of its own, which is what
// lets the helper (src/scripts/notepad.sh) write and read the data without
// this file ever holding it. A file chip is written as its path.
//
// What this file builds and parses is the PAGE SKELETON: the same text with
// each data line replaced by `<@img <stored name>>`. `save-html` expands the
// marker into the data; `import-html` turns each data line back into a stored
// picture and the marker. Escaped text cannot produce a line starting with
// `<`, and `import-html` refuses a file that has a marker line already.
//
// Open reads back only this format: the first five lines exactly as above
// (generator "rime-notepad 1"), the head ending in the fixed line before the
// note, the note holding nothing but escaped text and the picture tag, and
// the fixed ending. Anything else is not a notepad page and opens as text,
// shown as the characters it is.

var PAGE_GENERATOR = "rime-notepad 1";
var PAGE_HEAD = '<!DOCTYPE html>\n<html>\n<head>\n<meta charset="utf-8">\n<meta name="generator" content="' + PAGE_GENERATOR + '">\n';
var PAGE_STYLE = [
    "<style>",
    "body { margin: 2rem auto; max-width: 46rem; padding: 0 1rem; background: #ffffff; color: #1b1b1b;",
    "       font: 16px/1.5 system-ui, -apple-system, \"Segoe UI\", Roboto, sans-serif; }",
    ".note { white-space: pre-wrap; overflow-wrap: anywhere; }",
    ".note img { max-width: 100%; height: auto; vertical-align: bottom; }",
    "@media print { body { margin: 0; max-width: none; } .note img { break-inside: avoid; } }",
    "</style>"
].join("\n") + "\n";
var PAGE_OPEN = "</head>\n<body>\n<div class=\"note\">";
var PAGE_CLOSE = "</div>\n</body>\n</html>\n";
var PAGE_IMG_RE = /<img alt="Picture" width="(\d{1,6})" height="(\d{1,6})"\n<@img ([0-9a-f]{64}\.(?:png|jpg|jpeg|gif|webp|bmp))>\n>/g;

function escapePageText(s) {
    return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}

var PAGE_ENTITIES = { "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'" };

// Text between two pictures of a page, unescaped; null when it holds anything
// escapePageText cannot have written.
function unescapePageText(s) {
    if (/[<>]/.test(s)) return null;
    var bad = false;
    var out = s.replace(/&[^;&]*;?/g, function (e) {
        var v = PAGE_ENTITIES[e];
        if (v === undefined) { bad = true; return ""; }
        return v;
    });
    return bad ? null : out;
}

// The page's title: the note's first line with text in it, shortened.
function pageTitle(model) {
    var lines = String(model.text || "").replace(/\uFFFC/g, "").split("\n");
    for (var i = 0; i < lines.length; i++) {
        var l = lines[i].trim();
        if (l !== "") return l.length > 60 ? l.slice(0, 59) + "\u2026" : l;
    }
    return "Note";
}

// The page skeleton for a model. An object character with no object (Qt and
// the model disagreeing) is left out, as fromEditor does.
function pageSkeleton(model) {
    var t = String(model.text || "");
    var objs = model.objects || [];
    var k = 0;
    var body = "";
    var run = "";
    for (var i = 0; i < t.length; i++) {
        var c = t.charAt(i);
        if (c !== OBJ) { run += c; continue; }
        var o = objs[k++];
        if (!o) continue;
        if (o.type === "file") { run += o.path; continue; }
        body += escapePageText(run);
        run = "";
        body += '<img alt="Picture" width="' + Math.max(1, Math.round(o.w || 1)) + '" height="'
              + Math.max(1, Math.round(o.h || 1)) + '"\n<@img ' + o.file + ">\n>";
    }
    body += escapePageText(run);
    return PAGE_HEAD
        + '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
        + "<title>" + escapePageText(pageTitle(model)) + "</title>\n"
        + PAGE_STYLE + PAGE_OPEN + body + PAGE_CLOSE;
}

// The model in a page skeleton, or null when it is not one this file wrote.
// A stray object character in the text is dropped: it would read as a
// picture that is not there.
function parsePageSkeleton(skel) {
    var s = String(skel || "");
    if (s.indexOf(PAGE_HEAD) !== 0) return null;
    var open = s.indexOf(PAGE_OPEN);
    if (open < 0 || s.indexOf(PAGE_OPEN, open + 1) >= 0) return null;
    var head = s.slice(PAGE_HEAD.length, open);
    if (/(^|\n)<@img /.test(head)) return null;
    if (s.slice(-PAGE_CLOSE.length) !== PAGE_CLOSE) return null;
    var body = s.slice(open + PAGE_OPEN.length, s.length - PAGE_CLOSE.length);
    var text = "";
    var objects = [];
    var last = 0;
    var m;
    PAGE_IMG_RE.lastIndex = 0;
    while ((m = PAGE_IMG_RE.exec(body)) !== null) {
        var run = unescapePageText(body.slice(last, m.index));
        if (run === null) return null;
        text += cleanText(run) + OBJ;
        var w = Number(m[1]), h = Number(m[2]);
        if (w < 1 || h < 1 || w > MAX_DIM || h > MAX_DIM) return null;
        objects.push({ type: "image", file: m[3], w: w, h: h });
        last = PAGE_IMG_RE.lastIndex;
    }
    var tail = unescapePageText(body.slice(last));
    if (tail === null) return null;
    text += cleanText(tail);
    return { text: text, objects: objects };
}

// The helper's `import-html` answer, turned into what Open does:
//   { kind: "page", model, stage }   read back; the pictures wait in `stage`
//                                    until the page is accepted (import-commit)
//   { kind: "text", stage }          not a notepad page: open it as text
//   { kind: "refuse", reason, stage }
// `stage` is "" when the helper staged nothing; otherwise whoever gets this
// answer must commit or drop it.
function parseImport(out, name) {
    var s = String(out || "");
    var nl = s.indexOf("\n");
    var first = nl < 0 ? s : s.slice(0, nl);
    var p = first.split(" ");
    var n = baseName(name || "");
    if (p[0] === "ok") {
        var stage = /^\.import\.[A-Za-z0-9]{6}$/.test(p[1] || "") ? p[1] : "";
        if (stage === "") return { kind: "refuse", reason: n + " could not be read.", stage: "" };
        var model = parsePageSkeleton(s.slice(nl + 1));
        if (!model) return { kind: "text", stage: stage };
        if (model.text.length > TEXT_CAP)
            return { kind: "refuse", reason: n + " has more than 1 MB of text. The notepad opens up to 1 MB.", stage: stage };
        if (pictureCount(model) > PICTURE_CAP)
            return { kind: "refuse", reason: n + " has " + pictureCount(model) + " pictures. A note holds up to " + PICTURE_CAP + ".", stage: stage };
        return { kind: "page", model: model, stage: stage };
    }
    var r = function (reason) { return { kind: "refuse", reason: reason, stage: "" }; };
    if (p[0] === "foreign") return { kind: "text", stage: "" };
    if (p[0] === "big") return r("A picture in " + n + " is " + sizeText(Number(p[1]) || 0) + ". The limit is 20 MB a picture.");
    if (p[0] === "total") return r("The pictures in " + n + " come to more than 100 MB. The notepad opens up to 100 MB of pictures.");
    if (p[0] === "toobig") return r(n + " is " + sizeText(Number(p[1]) || 0) + ". The notepad opens pages up to " + sizeText(PAGE_FILE_CAP) + ".");
    if (p[0] === "many") return r(n + " has more than " + PICTURE_CAP + " pictures. A note holds up to " + PICTURE_CAP + ".");
    if (p[0] === "long") return r(n + " has more than " + sizeText(PAGE_TEXT_CAP) + " of text and markup. The notepad opens up to 1 MB of text.");
    if (p[0] === "bad") return r("A picture in " + n + " is damaged, so the page was not opened.");
    if (p[0] === "missing") return r("There is no file at " + n + ".");
    return r(n + " could not be read.");
}

// ── State file ──────────────────────────────────────────────────────────────

function defaultView() {
    return { x: -1, y: -1, w: 0, h: 0, mono: false, wrap: true };
}

function emptyState() {
    return { version: 1, note: { text: "", objects: [] }, view: defaultView() };
}

// What is on disk, made safe to use. Only called for a file that EXISTS
// (read-state says "missing" otherwise), so an empty one is not a new note:
// it is what a crash between create and write leaves.
//   kind "ok"      a version-1 note; `clean` is false if an object in it had
//                  to be dropped (then nothing may be garbage-collected: the
//                  note no longer says everything it refers to)
//   kind "corrupt" not a version-1 note of the expected shape: empty, not
//                  JSON, not an object, no version, a note without text or
//                  objects. NotepadState keeps a copy before anything is
//                  written over it.
//   kind "newer"   a version this shell does not know: written by a newer
//                  Rime Shell (and read now after a rollback). Never written
//                  over, never collected against.
// `corrupt` is kept for the callers that only ask that.
function parseState(raw) {
    var st = emptyState();
    var bad = function (kind) { return { state: emptyState(), kind: kind, corrupt: kind === "corrupt", clean: false, version: 0, gen: 0 }; };
    var s = String(raw || "");
    if (s.trim() === "") return bad("corrupt");
    var d;
    try { d = JSON.parse(s); } catch (e) { return bad("corrupt"); }
    if (!d || typeof d !== "object" || Array.isArray(d)) return bad("corrupt");
    if (typeof d.version !== "number" || !isFinite(d.version) || Math.floor(d.version) !== d.version || d.version < 1) return bad("corrupt");
    if (d.version > STATE_VERSION) { var nw = bad("newer"); nw.version = d.version; return nw; }
    var n = d.note;
    if (!n || typeof n !== "object" || Array.isArray(n) || typeof n.text !== "string" || !Array.isArray(n.objects)) return bad("corrupt");
    var text = n.text.replace(/\r\n?/g, "\n");
    var raws = n.objects;
    // Pair each object character with its object; drop the ones that are not
    // valid, together with their character.
    var parts = text.split(OBJ);
    var out = parts[0];
    var objects = [];
    var dropped = 0;
    for (var i = 1; i < parts.length; i++) {
        var o = raws[i - 1];
        if (validObject(o)) { objects.push(cleanObject(o)); out += OBJ; } else dropped++;
        out += parts[i];
    }
    if (raws.length !== parts.length - 1) dropped++;
    st.note = { text: out, objects: objects };
    var v = d.view && typeof d.view === "object" ? d.view : {};
    var num = function (x, dflt) { return typeof x === "number" && isFinite(x) ? Math.round(x) : dflt; };
    st.view = {
        x: num(v.x, -1), y: num(v.y, -1), w: num(v.w, 0), h: num(v.h, 0),
        mono: v.mono === true, wrap: v.wrap !== false
    };
    var gen = typeof d.gen === "number" && isFinite(d.gen) && d.gen >= 0 ? Math.floor(d.gen) : 0;
    return { state: st, kind: "ok", corrupt: false, clean: dropped === 0, version: d.version, gen: gen };
}

// The note as it is compared: two serialisations are equal when the note and
// the view are, whatever generation either was written with.
function serializeState(st) {
    return JSON.stringify({ version: STATE_VERSION, note: st.note, view: st.view }) + "\n";
}

// The bytes written: the same, with the write's generation second, where the
// helper's `state` mode reads it (within the first 64 bytes). Each write takes
// a higher one, so a write that started earlier cannot replace a later one.
// A shell without the field reads it as an unknown key and ignores it.
function stateFileText(st, gen) {
    return JSON.stringify({ version: STATE_VERSION, gen: Math.max(0, Math.floor(gen)), note: st.note, view: st.view }) + "\n";
}

// The generation in a state file's text, as the helper reads it: the first
// "gen":<digits> (spaces allowed around the colon) in its first 64
// characters (at least 64 bytes), else 0. Used
// for a file that did not parse too, so a later write is never refused for a
// number the parser did not see.
function fileGen(raw) {
    var m = /"gen"\s*:\s*(\d+)/.exec(String(raw || "").slice(0, 64));
    return m ? Number(m[1]) : 0;
}

// Runs `action` exactly once: when `start(done)` calls done (the note is on
// disk, or the write failed), or when the cap that `arm(go)` sets up fires,
// whichever comes first; at once when start returns anything but true
// (nothing to wait for) or throws, or when arm throws. Nothing the notepad
// does can stop or hold a power action past the cap.
function gate(start, action, arm) {
    var ran = false;
    var go = function () { if (ran) return; ran = true; action(); };
    try { arm(go); } catch (e) { go(); return; }
    var waiting = false;
    try { waiting = start(go) === true; } catch (e2) { waiting = false; }
    if (!waiting) go();
}

// The notice for kept copies, and the question before they are deleted.
// `why`: what put one there in this session ("trimmed", "pictures", or ""
// for a note that did not parse, or a copy from an earlier session).
function keptNotice(n, why, pictures) {
    var copies = n === 1 ? "A copy of an earlier note is" : n + " copies of earlier notes are";
    var lead = why === "trimmed"
        ? "Part of the saved note could not be read and was left out. "
        : why === "pictures"
            ? "There was no saved note, but " + pictures + (pictures === 1 ? " stored picture was" : " stored pictures were") + " found. "
            : "";
    return lead + copies + " kept beside this one (the newest 5 are kept). Unused pictures are not cleaned up until "
        + (n === 1 ? "it is" : "they are") + " deleted.";
}
function discardLabel(n) { return n === 1 ? "Delete copy" : "Delete " + n + " copies"; }
function discardQuestion(n) {
    return n === 1 ? "Delete the kept copy? It cannot be brought back."
                   : "Delete all " + n + " kept copies? They cannot be brought back.";
}

// ── Stored pictures ─────────────────────────────────────────────────────────

// Whether stored pictures may be collected at all. Only on positive evidence
// of what the note refers to: a version-1 note read cleanly, with no object
// dropped from it on the way in (`clean`). A note that did not parse, could
// not be read, is not there, or was written by a newer shell refers to
// nothing this shell can know, and collecting against it would delete every
// picture. While a kept copy of an unreadable note exists
// (notepad.json.unreadable*), the pictures it names are not known either, so
// nothing is collected until the user discards it.
function gcAllowed(loadState, unreadableCopies, clean) {
    return loadState === "ok" && unreadableCopies === 0 && clean === true;
}

// The helper's `list` answer: one "<mtime> <name>" per line.
function parseListing(text) {
    var out = [];
    String(text || "").split("\n").forEach(function (line) {
        var m = /^(\d+)(?:\.\d+)? (.+)$/.exec(line);
        if (m) out.push({ name: m[2], mtime: Number(m[1]) });
    });
    return out;
}

// Which stored files to delete: names in the image directory that look like
// a stored picture, that no object refers to, and that are older than
// `since` (seconds): a picture stored while the listing was being read
// belongs to a paste that is still arriving. Anything else in the directory
// (a temporary file mid-paste, something the user put there) is never
// chosen. `entries` are names or {name, mtime}.
function gcVictims(entries, objects, since) {
    var keep = {};
    (objects || []).forEach(function (o) { if (o && o.type === "image") keep[o.file] = true; });
    return (entries || []).map(function (e) { return typeof e === "string" ? { name: e, mtime: 0 } : e; })
        .filter(function (e) {
            return STORED_RE.test(e.name) && !keep[e.name] && (since === undefined || e.mtime < since);
        })
        .map(function (e) { return e.name; });
}

// ── Reading and writing the state file ──────────────────────────────────────

// The helper's `read-state` answer: "missing <copies>", "error <reason>", or
// "ok <copies>" followed by the file. <copies> counts kept unreadable notes.
function parseReadState(out) {
    var s = String(out || "");
    var nl = s.indexOf("\n");
    var first = nl < 0 ? s : s.slice(0, nl);
    var m = /^(ok|missing) (\d+)(?: (\d+))?$/.exec(first);
    if (m) return { kind: m[1], copies: Number(m[2]), pictures: Number(m[3] || 0),
                    raw: m[1] === "ok" ? s.slice(nl + 1) : "", reason: "" };
    var e = /^error ?(.*)$/.exec(first);
    return { kind: "error", copies: 0, pictures: 0, raw: "", reason: e && e[1] !== "" ? e[1] : "it could not be read" };
}

// A write that failed is tried again after 1, 2, 4… seconds, at most 30.
function retryDelay(attempt) {
    return Math.min(30000, 1000 * Math.pow(2, Math.max(0, attempt - 1)));
}

// Whether the editor's object ids must be read again from its HTML. The
// count of object characters says when one was added or removed, but not
// when one was REPLACED by another in the same edit (a picture pasted over a
// selected picture, an undo of that): `structural` is set for every edit that
// can do that, and then the count is not trusted.
function needIds(prevCount, count, structural) {
    return structural === true || prevCount !== count;
}

// The helper's `store` and `paste` answers: "image <name> <bytes>",
// "big <bytes>", "missing", "error".
function parseStored(line) {
    var p = String(line || "").trim().split(/\s+/);
    if (p[0] === "image" && STORED_RE.test(p[1] || "")) return { ok: true, file: p[1], reason: "" };
    if (p[0] === "big" && /^\d+$/.test(p[1] || "")) return { ok: false, file: "", reason: imageCheck(Number(p[1])).reason };
    if (p[0] === "missing") return { ok: false, file: "", reason: "That file is gone." };
    if (p[0] === "notimage") return { ok: false, file: "", reason: "That file is not a picture, whatever its name says." };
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
    var W = clampDim(w), H = clampDim(h);
    if (W <= maxW) return { w: Math.round(W), h: Math.round(H) };
    return { w: Math.round(maxW), h: Math.max(1, Math.round(H * maxW / W)) };
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        OBJ: OBJ, IMAGE_CAP: IMAGE_CAP, TEXT_CAP: TEXT_CAP, STORED_RE: STORED_RE,
        IMPORT_CAP: IMPORT_CAP, PAGE_TEXT_CAP: PAGE_TEXT_CAP, PAGE_GENERATOR: PAGE_GENERATOR,
        PAGE_FILE_CAP: PAGE_FILE_CAP, PICTURE_CAP: PICTURE_CAP, MAX_DIM: MAX_DIM, STATE_VERSION: STATE_VERSION,
        pictureCapCheck: pictureCapCheck, pictureCount: pictureCount, clampDim: clampDim,
        isPageName: isPageName, hasPictures: hasPictures, saveFormat: saveFormat, saveExt: saveExt, offerName: offerName,
        savedEverything: savedEverything, parseSaved: parseSaved, pasteTextCheck: pasteTextCheck,
        escapePageText: escapePageText, pageTitle: pageTitle, pageSkeleton: pageSkeleton,
        parsePageSkeleton: parsePageSkeleton, parseImport: parseImport, gcAllowed: gcAllowed,
        parseListing: parseListing, parseReadState: parseReadState, retryDelay: retryDelay, needIds: needIds,
        defaultFileName: defaultFileName, documentsDir: documentsDir, resolvePath: resolvePath,
        dirName: dirName, baseName: baseName, fileUrl: fileUrl, shortPath: shortPath, extOf: extOf, isImageName: isImageName,
        parseProbe: parseProbe, openDecision: openDecision, openNeedsConfirm: openNeedsConfirm,
        saveDecision: saveDecision, imageCheck: imageCheck, sizeText: sizeText,
        pasteKind: pasteKind, parseUriList: parseUriList, cleanText: cleanText,
        escapeHtml: escapeHtml, textHtml: textHtml, insertHtml: insertHtml, toHtml: toHtml,
        objectIds: objectIds, fromEditor: fromEditor, counts: counts, isEmpty: isEmpty,
        exportText: exportText, emptyState: emptyState, defaultView: defaultView,
        parseState: parseState, serializeState: serializeState, stateFileText: stateFileText, gcVictims: gcVictims,
        fileGen: fileGen, gate: gate, keptNotice: keptNotice, discardLabel: discardLabel, discardQuestion: discardQuestion,
        parseStored: parseStored, clampRect: clampRect, resizeRect: resizeRect, displaySize: displaySize
    };
}
