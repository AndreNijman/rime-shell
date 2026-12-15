#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  notepad-test.js — what src/services/notepad.js decides for the notepad.
//
//      node tests/notepad-test.js
//
//  Drives the file the shell loads, not a copy of it. Spawns no process and
//  reads no file, so nothing here can skip.
//
//  The load-bearing groups:
//    * the saved note round-trips, with pictures and file chips in it, through
//      the same two functions the editor uses (toHtml out, fromEditor back);
//    * a state file that is damaged or hand-edited cannot put an object in
//      the note that the shell would then trust (a picture name outside the
//      image directory, a relative file path);
//    * garbage collection only ever picks stored pictures nothing refers to,
//      and never a name that is not a stored picture;
//    * the pad is put back on screen whatever the saved place and the screen;
//    * a saved page (.html) round-trips text and pictures exactly, escapes
//      everything a note can hold, and parses back only what it wrote: a
//      page with a script, an outside picture or anything else in it is not
//      one (it then opens as text);
//    * garbage collection does nothing unless the note was read cleanly and
//      no unreadable copy of an older one is kept;
//    * a write that failed is retried, a load error is told from a new note,
//      a save that left pictures out does not count as saved.
//  tests/notepad-helper-test.js drives the helper script that writes and
//  reads the pages.
// ─────────────────────────────────────────────────────────────────────────────
"use strict";

const path = require("path");
const N = require(path.join(__dirname, "..", "src", "services", "notepad.js"));

let failed = 0, passed = 0;
function check(name, got, want) {
    if (JSON.stringify(got) === JSON.stringify(want)) { passed++; console.log(`ok   ${name}`); }
    else { failed++; console.error(`FAIL ${name}\n  got:  ${JSON.stringify(got)}\n  want: ${JSON.stringify(want)}`); }
}
function truthy(name, v) { check(name, !!v, true); }

const O = N.OBJ;
const SHA = "a".repeat(64), SHA2 = "b".repeat(64), SHA3 = "c".repeat(64);
const img = (f, w, h) => ({ type: "image", file: f, w: w, h: h });
const chip = (p) => ({ type: "file", path: p, name: N.baseName(p) });

// ── A stand-in for Qt's editor: what TextEdit hands back for a document. ────
// getText(): paragraphs separated by U+2029, each object one U+FFFC. The HTML
// carries each placeholder's id in its source. Built from toHtml's own output,
// so a change to toHtml that drops an object or a line shows up here.
function editorOf(html) {
    const body = html.replace(/^[\s\S]*<body>/, "").replace(/<\/body>[\s\S]*$/, "");
    const paras = body.split("</p>").filter((p) => p !== "");
    const plain = paras.map((p) => {
        if (p.indexOf("-qt-paragraph-type:empty") >= 0) return "";
        return p.replace(/^<p[^>]*>/, "").replace(/<img[^>]*\/>/g, O)
            .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&amp;/g, "&");
    }).join("\u2029");
    return { plain: plain, ids: N.objectIds(html) };
}
function roundTrip(model) {
    const registry = {};
    let next = 1;
    const html = N.toHtml(model, (o) => {
        const id = next++;
        registry[id] = Object.assign({ missing: false }, o);
        return '<img src="file:///usr/share/rime-shell/src/assets/notepad-slot.png?o=' + id + '" width="10" height="10" />';
    });
    const e = editorOf(html);
    return N.fromEditor(e.plain, e.ids, registry);
}

// ── Round trips ─────────────────────────────────────────────────────────────
{
    const m = { text: "Shopping\n" + O + "\nmilk & <eggs>\n\n  two  spaces\ttab\n" + O + " see " + O,
                objects: [img(SHA + ".png", 800, 600), chip("/home/u/Docs/report final.pdf"), img(SHA2 + ".jpg", 40, 30)] };
    check("a note with two pictures and a file comes back the same", roundTrip(m), m);
}
check("an empty note round-trips", roundTrip({ text: "", objects: [] }), { text: "", objects: [] });
check("blank lines at both ends survive", roundTrip({ text: "\n\nx\n\n", objects: [] }), { text: "\n\nx\n\n", objects: [] });
check("only a picture", roundTrip({ text: O, objects: [img(SHA + ".png", 1, 1)] }), { text: O, objects: [img(SHA + ".png", 1, 1)] });
check("HTML in the text stays text", roundTrip({ text: '<b>not bold</b> &amp; "q"', objects: [] }),
      { text: '<b>not bold</b> &amp; "q"', objects: [] });

// fromEditor on Qt's separators and a disagreement over the count.
check("U+2028 (a line break) and U+2029 (a paragraph) both read as a newline",
      N.fromEditor("a\u2028b\u2029c", [], {}), { text: "a\nb\nc", objects: [] });
check("a non-breaking space reads as a space", N.fromEditor("a\u00A0b", [], {}).text, "a b");
check("an object character with no id is dropped, not paired with another object",
      N.fromEditor("x" + O + "y" + O, [7], { 7: img(SHA + ".png", 2, 2) }),
      { text: "x" + O + "y", objects: [img(SHA + ".png", 2, 2)] });
check("an id the registry does not know is dropped with its character",
      N.fromEditor(O + "z", [99], {}), { text: "z", objects: [] });
check("registry-only fields (missing) are not saved",
      N.fromEditor(O, [1], { 1: Object.assign({ missing: true }, chip("/x/y.txt")) }).objects, [chip("/x/y.txt")]);

check("objectIds reads ids in document order",
      N.objectIds('<p><img src="file:///a/notepad-slot.png?o=12" width="1" height="1" />x<img src="file:///a/notepad-slot.png?o=3" /></p>'),
      [12, 3]);
check("objectIds ignores an image without an id", N.objectIds('<img src="file:///a/b.png" />'), []);

// ── Inserting text ──────────────────────────────────────────────────────────
check("one line goes in inline, escaped", N.insertHtml("a<b>&c"),
      '<span style="white-space:pre-wrap;">a&lt;b&gt;&amp;c</span>');
truthy("several lines go in as paragraphs", N.insertHtml("a\nb").indexOf("</p><p") > 0);
check("pasted text loses CR and object characters", N.cleanText("a\r\nb\rc" + O + "d"), "a\nb\ncd");
truthy("an empty line uses Qt's empty-paragraph marker", N.textHtml("a\n\nb").indexOf("-qt-paragraph-type:empty") > 0);

// ── State file ──────────────────────────────────────────────────────────────
{
    const st = { version: 1, note: { text: "hi " + O + O, objects: [img(SHA3 + ".webp", 9, 9), chip("/tmp/a b.txt")] },
                 view: { x: 10, y: 20, w: 400, h: 300, mono: true, wrap: false } };
    check("state serialises and parses back", N.parseState(N.serializeState(st)),
          { state: st, kind: "ok", corrupt: false, clean: true, version: 1, gen: 0 });
    // The generation is written second, where the helper reads it, and read back.
    const t = N.stateFileText(st, 41);
    check("the state file carries its write's generation in its first 64 bytes",
          /"gen":41,/.test(t.slice(0, 64)) && t.indexOf('{"version":1,"gen":41,') === 0, true);
    check("…and parses back with it, the note unchanged", [N.parseState(t).gen, N.parseState(t).state], [41, st]);
    check("…and compares equal to the same note at another generation",
          N.serializeState(N.parseState(N.stateFileText(st, 7)).state), N.serializeState(N.parseState(t).state));
    check("a generation that is not a non-negative number reads as 0",
          [N.parseState(t.replace('"gen":41', '"gen":-3')).gen, N.parseState(t.replace('"gen":41', '"gen":"9"')).gen], [0, 0]);
}
const v1 = (note, view) => JSON.stringify(Object.assign({ version: 1, note: note }, view ? { view: view } : {}));
// An existing state file that does not hold a version-1 note is never read as
// an empty one: that is what deleted every stored picture.
for (const [what, raw] of [["an empty file (a crash between create and write)", ""], ["only whitespace", " \n"],
                           ["{}", "{}"], ["[]", "[]"], ["null", "null"], ["a number", "7"],
                           ["no version", JSON.stringify({ note: { text: "", objects: [] } })],
                           ["version 0", JSON.stringify({ version: 0, note: { text: "", objects: [] } })],
                           ["version \"1\"", JSON.stringify({ version: "1", note: { text: "", objects: [] } })],
                           ["version 1.5", JSON.stringify({ version: 1.5, note: { text: "", objects: [] } })],
                           ["no note", JSON.stringify({ version: 1 })],
                           ["a note without text", JSON.stringify({ version: 1, note: { objects: [] } })],
                           ["a note without objects", JSON.stringify({ version: 1, note: { text: "" } })]])
    check("state file " + what + " is corrupt, not an empty note",
          [N.parseState(raw).kind, N.parseState(raw).corrupt, N.parseState(raw).clean], ["corrupt", true, false]);
check("a version-2 state file is newer: refused, not read and not corrupt",
      (({ kind, corrupt, clean, version }) => ({ kind, corrupt, clean, version }))(N.parseState(JSON.stringify({ version: 2, note: { pages: [] } }))),
      { kind: "newer", corrupt: false, clean: false, version: 2 });
check("a clean version-1 note with no pictures is clean (it can be collected against)",
      [N.parseState(v1({ text: "", objects: [] })).kind, N.parseState(v1({ text: "", objects: [] })).clean], ["ok", true]);
check("a file that does not parse is reported as corrupt", N.parseState("{oops").corrupt, true);
check("a picture name outside the image directory is dropped with its character",
      N.parseState(v1({ text: "a" + O + "b" + O, objects: [{ type: "image", file: "../../.ssh/id_rsa", w: 1, h: 1 }, img(SHA + ".png", 1, 1)] })).state.note,
      { text: "ab" + O, objects: [img(SHA + ".png", 1, 1)] });
check("…and the note is then not clean: nothing is collected against it",
      N.parseState(v1({ text: "a" + O, objects: [{ type: "image", file: "../x", w: 1, h: 1 }] })).clean, false);
check("an object character with no object makes the note not clean",
      N.parseState(v1({ text: O + O, objects: [img(SHA + ".png", 1, 1)] })).clean, false);
check("a stored 1x999999 picture is clamped on load, so a wedged note opens",
      N.parseState(v1({ text: O, objects: [img(SHA + ".png", 1, 999999)] })).state.note.objects[0], img(SHA + ".png", 1, 16384));
check("…and is never laid out taller than the clamp", N.displaySize(1, 999999, 600), { w: 1, h: 16384 });
check("a relative file path is dropped",
      N.parseState(v1({ text: O, objects: [{ type: "file", path: "x.txt" }] })).state.note,
      { text: "", objects: [] });
check("a view with junk gets defaults", N.parseState(v1({ text: "", objects: [] }, { x: "1", w: null, mono: 1 })).state.view,
      N.defaultView());

// ── Garbage collection ──────────────────────────────────────────────────────
check("only stored pictures nothing refers to are chosen",
      N.gcVictims([SHA + ".png", SHA2 + ".jpg", SHA3 + ".gif"], [img(SHA2 + ".jpg", 1, 1), chip("/x/" + SHA + ".png")]),
      [SHA + ".png", SHA3 + ".gif"]);
check("temporary files and anything else in the directory are never chosen",
      N.gcVictims([".paste.AbC123", ".store.x", "notes.txt", "A".repeat(64) + ".png", SHA + ".exe", ""], []), []);
check("nothing stored, nothing chosen", N.gcVictims([], [img(SHA + ".png", 1, 1)]), []);

// ── Size limits ─────────────────────────────────────────────────────────────
check("a picture at the 20 MB limit is taken", N.imageCheck(20 * 1024 * 1024).ok, true);
check("one byte over is refused, with its size", N.imageCheck(20 * 1024 * 1024 + 1),
      { ok: false, reason: "That picture is 20 MB. The limit is 20 MB." });
check("the helper's `big` answer becomes the same refusal", N.parseStored("big 31457280"),
      { ok: false, file: "", reason: "That picture is 30 MB. The limit is 20 MB." });
check("the helper's stored name is taken", N.parseStored("image " + SHA + ".png 1234"), { ok: true, file: SHA + ".png", reason: "" });
check("a stored name that is not a content hash is not", N.parseStored("image ../evil.png 1").ok, false);

// ── Open and save decisions ─────────────────────────────────────────────────
const probe = (s) => N.parseProbe(s);
check("probe: a text file", probe("file 120 0"), { exists: true, dir: false, special: false, unreadable: false, size: 120, binary: false, link: "", foreignLink: false });
check("probe: a symlink names the file it resolves to", [probe("file 3 0\nlink 1 /home/u/real note.txt").link, probe("file 3 0\nlink 1 /x").foreignLink], ["/home/u/real note.txt", false]);
check("Save over a link asks about the file it resolves to, by name",
      N.saveDecision("/d/l.txt", probe("file 3 0\nlink 1 /home/u/real.txt")),
      { action: "confirm", reason: "l.txt is a link to /home/u/real.txt. Replace /home/u/real.txt?" });
check("Save refuses someone else's link in a shared folder",
      N.saveDecision("/tmp/l.txt", probe("file 3 0\nlink 0 /home/v/x.txt")).action, "refuse");
check("Save refuses someone else's dangling link in a shared folder too",
      N.saveDecision("/tmp/l.txt", probe("missing\nlink 0 /nowhere")).action, "refuse");
check("open refuses a FIFO or device, saying it is not a regular file",
      N.openDecision("/d/fifo", probe("special")).reason, "fifo is not a regular file, so it cannot be opened.");
check("open refuses an unreadable file, saying so (not 'there is no file')",
      N.openDecision("/d/secret.txt", probe("unreadable")).reason, "secret.txt cannot be read (no permission).");
check("open of a .html file asks the helper first", N.openDecision("/d/n.html", probe("file 50000000 0")).action, "page");
check("…and as text it is held to the text cap", N.openDecision("/d/n.html", probe("file 50000000 0"), true).action, "refuse");
check("save refuses a FIFO", N.saveDecision("/d/fifo", probe("special")).action, "refuse");
check("probe: missing", probe("missing").exists, false);
check("open a text file", N.openDecision("/d/a.txt", probe("file 1048576 0")).action, "text");
check("open refuses text over 1 MB", N.openDecision("/d/a.log", probe("file 1048577 0")).action, "refuse");
check("open refuses a binary file", N.openDecision("/d/a.bin", probe("file 10 1")),
      { action: "refuse", reason: "a.bin is not a text file." });
check("open puts a picture in inline", N.openDecision("/d/P.JPG", probe("file 5000000 1")).action, "image");
check("open refuses a picture over 20 MB", N.openDecision("/d/p.png", probe("file 20971521 1")).action, "refuse");
check("open refuses a folder", N.openDecision("/d", probe("dir")).action, "refuse");
check("open refuses what is not there", N.openDecision("/d/x", probe("missing")).action, "refuse");
check("Open asks before replacing unsaved text", N.openNeedsConfirm(false, false), true);
check("…not when the note is empty", N.openNeedsConfirm(true, false), false);
check("…not when it was just saved or opened", N.openNeedsConfirm(false, true), false);
check("save to a new file writes", N.saveDecision("/d/n.txt", probe("missing")).action, "write");
check("save over a file asks first", N.saveDecision("/d/n.txt", probe("file 3 0")),
      { action: "confirm", reason: "n.txt already exists. Replace it?" });
check("save onto a folder is refused", N.saveDecision("/d", probe("dir")).action, "refuse");
check("save with no name is refused", N.saveDecision("", probe("missing")).action, "refuse");

// ── Names and paths ─────────────────────────────────────────────────────────
check("default file name", N.defaultFileName(new Date(2026, 0, 5)), "note-2026-01-05.txt");
check("Documents from user-dirs.dirs", N.documentsDir("/home/u", 'XDG_DOCUMENTS_DIR="$HOME/Docs"\n'), "/home/u/Docs");
check("Documents when user-dirs points it at home", N.documentsDir("/home/u", 'XDG_DOCUMENTS_DIR="$HOME/"'), "/home/u/Documents");
check("Documents with no user-dirs", N.documentsDir("/home/u", ""), "/home/u/Documents");
check("~ expands", N.resolvePath("~/x/y.txt", "/home/u", "/home/u/Documents"), "/home/u/x/y.txt");
check("a bare name lands in Documents", N.resolvePath("n.txt", "/home/u", "/home/u/Documents"), "/home/u/Documents/n.txt");
check("an absolute path stays", N.resolvePath("/tmp//a/./b.txt", "/home/u", "/d"), "/tmp/a/b.txt");
check("a path with # and % and a space is a URL that loads as itself",
      N.fileUrl("/home/u/notes #2/100% done.png"), "file:///home/u/notes%20%232/100%25%20done.png");
check("short path", N.shortPath("/home/u/Documents/a.txt", "/home/u"), "~/Documents/a.txt");
check("short path leaves a neighbour alone", N.shortPath("/home/user2/a", "/home/u"), "/home/user2/a");

// ── The clipboard ───────────────────────────────────────────────────────────
check("files win over the path as text", N.pasteKind("x-special/gnome-copied-files\ntext/uri-list\ntext/plain"), { kind: "files", mime: "text/uri-list" });
check("a copied picture is a picture, not its HTML", N.pasteKind(["text/html", "image/png"]), { kind: "image", mime: "image/png" });
check("HTML alone is text (plain)", N.pasteKind(["text/html", "text/plain;charset=utf-8"]).kind, "text");
check("uri-list: file URIs only, percent-decoded, comments skipped",
      N.parseUriList("# copied\r\nfile:///home/u/My%20File.pdf\r\nhttps://example.com/x\nfile://localhost/tmp/a.png\n"),
      ["/home/u/My File.pdf", "/tmp/a.png"]);

// ── Export and counts ───────────────────────────────────────────────────────
{
    const m = { text: "see " + O + " and " + O + "\nend", objects: [img(SHA + ".png", 1, 1), chip("/home/u/r.pdf")] };
    check("export leaves pictures out and writes a file as its path", N.exportText(m), "see  and /home/u/r.pdf\nend");
    check("counts: objects and newlines are not characters", N.counts(m), { chars: 12, lines: 2, objects: 2 });
}
check("an empty note has no lines", N.counts({ text: "" }), { chars: 0, lines: 0, objects: 0 });

// ── Geometry ────────────────────────────────────────────────────────────────
const area = { w: 1920, h: 1080 }, min = { w: 420, h: 240 };
{
    const r = N.clampRect({ x: -1, y: -1, w: 0, h: 0 }, area, min, 8);
    truthy("first open: on screen, at least the minimum", r.x >= 8 && r.y >= 8 && r.x + r.w <= 1912 && r.y + r.h <= 1072 && r.w >= 420 && r.h >= 240);
}
check("a saved place on screen is kept", N.clampRect({ x: 100, y: 50, w: 500, h: 400 }, area, min, 8), { x: 100, y: 50, w: 500, h: 400 });
check("a place off a monitor that went away comes back on screen",
      N.clampRect({ x: 3000, y: 1500, w: 500, h: 400 }, area, min, 8), { x: 1412, y: 672, w: 500, h: 400 });
check("a pad bigger than a smaller screen shrinks to it",
      N.clampRect({ x: 0, y: 0, w: 2400, h: 1400 }, { w: 1280, h: 720 }, min, 8), { x: 8, y: 8, w: 1264, h: 704 });
check("a screen smaller than the minimum still gets the whole pad on it",
      N.clampRect({ x: 10, y: 10, w: 500, h: 300 }, { w: 400, h: 200 }, min, 0), { x: 0, y: 0, w: 400, h: 200 });
check("resize from the right grows", N.resizeRect({ x: 100, y: 100, w: 500, h: 400 }, { r: 1 }, 50, 0, area, min), { x: 100, y: 100, w: 550, h: 400 });
check("resize from the left keeps the right edge", N.resizeRect({ x: 100, y: 100, w: 500, h: 400 }, { l: 1 }, 30, 0, area, min), { x: 130, y: 100, w: 470, h: 400 });
check("resize stops at the minimum", N.resizeRect({ x: 100, y: 100, w: 500, h: 400 }, { l: 1, t: 1 }, 400, 400, area, min), { x: 180, y: 260, w: 420, h: 240 });
check("resize stops at the screen", N.resizeRect({ x: 100, y: 100, w: 500, h: 400 }, { r: 1, b: 1 }, 5000, 5000, area, min), { x: 100, y: 100, w: 1820, h: 980 });
check("a picture narrower than the pad keeps its size", N.displaySize(300, 200, 500), { w: 300, h: 200 });
check("a wide picture is scaled to the pad", N.displaySize(1600, 900, 400), { w: 400, h: 225 });

// ── Saving with pictures: a page ────────────────────────────────────────────
const P = SHA + ".png", Q = SHA2 + ".jpg";
const rt = (m) => N.parsePageSkeleton(N.pageSkeleton(m));
check("a page round-trips text and pictures",
      rt({ text: "Shopping\n" + O + "\nmilk " + O, objects: [img(P, 800, 600), img(Q, 3, 4)] }),
      { text: "Shopping\n" + O + "\nmilk " + O, objects: [img(P, 800, 600), img(Q, 3, 4)] });
check("a picture first and last, and two in a row",
      rt({ text: O + "a" + O + O, objects: [img(P, 1, 1), img(Q, 2, 2), img(P, 1, 1)] }),
      { text: O + "a" + O + O, objects: [img(P, 1, 1), img(Q, 2, 2), img(P, 1, 1)] });
const nasty = "<script>alert('x')</script> & \"q\" &amp; &lt; </div>\n  two  spaces\ttab\n\n<@img " + P + ">\n@@IMG";
check("text with < & > \" ' and the page's own markers round-trips as text", rt({ text: nasty, objects: [] }), { text: nasty, objects: [] });
truthy("…written escaped: no tag, no marker line from the text",
       !/<script|<\/div>\n  two|\n<@img /.test(N.pageSkeleton({ text: nasty, objects: [] }).split('<div class="note">')[1]));
check("every one of < & > \" ' is escaped", N.escapePageText("<&>\"'"), "&lt;&amp;&gt;&quot;&#39;");
check("whitespace is kept exactly", rt({ text: "  a\t\tb  \n\n\n c ", objects: [] }).text, "  a\t\tb  \n\n\n c ");
check("a file chip is written as its path (and reads back as text)",
      rt({ text: "see " + O + " ok", objects: [chip("/home/u/a <b>.pdf")] }), { text: "see /home/u/a <b>.pdf ok", objects: [] });
check("an object character with no object is left out",
      rt({ text: "a" + O + "b" + O, objects: [img(P, 5, 5)] }), { text: "a" + O + "b", objects: [img(P, 5, 5)] });
const sk = N.pageSkeleton({ text: "x", objects: [] });
check("a U+FFFC in a page's text is dropped, not taken for a picture",
      N.parsePageSkeleton(sk.replace(">x</div>", ">x" + O + "y</div>")), { text: "xy", objects: [] });
truthy("the page names its generator", sk.indexOf('<meta name="generator" content="rime-notepad 1">') > 0);
truthy("the page is styled with pre-wrap and nothing outside it",
       /white-space: pre-wrap/.test(sk) && !/https?:|url\(|<script|<link|@import/i.test(sk));
check("the title is the first line with text", N.pageTitle({ text: "\n " + O + "\n  Groceries \nx", objects: [] }), "Groceries");
check("a page with another generator is not ours", N.parsePageSkeleton(sk.replace("rime-notepad 1", "rime-notepad 2")), null);
check("a page with no generator is not ours", N.parsePageSkeleton(sk.replace('<meta name="generator" content="rime-notepad 1">\n', "")), null);
check("a script in the note is not ours", N.parsePageSkeleton(sk.replace(">x</div>", "><script>alert(1)</script></div>")), null);
check("an outside picture is not ours",
      N.parsePageSkeleton(sk.replace(">x</div>", '><img src="https://example.invalid/a.png"></div>')), null);
check("a picture tag with extra attributes is not ours",
      N.parsePageSkeleton(N.pageSkeleton({ text: O, objects: [img(P, 1, 1)] }).replace('alt="Picture"', 'alt="Picture" onerror="x()"')), null);
check("a marker in the head is not ours", N.parsePageSkeleton(sk.replace("<style>", "<@img " + P + ">\n<style>")), null);
check("an entity escapePageText does not write is not ours", N.parsePageSkeleton(sk.replace(">x</div>", ">&nbsp;</div>")), null);
check("two notes in one page are not ours", N.parsePageSkeleton(sk.replace("</div>\n</body>", '</div><div class="note">y</div>\n</body>')), null);
check("a page cut short is not ours", N.parsePageSkeleton(sk.slice(0, -10)), null);
check("a zero-sized picture is not ours",
      N.parsePageSkeleton(N.pageSkeleton({ text: O, objects: [img(P, 1, 1)] }).replace('width="1"', 'width="0"')), null);
check("import ok: the model, and the staged pictures to commit",
      N.parseImport("ok .import.Ab12Cd\n" + N.pageSkeleton({ text: "a" + O, objects: [img(P, 2, 3)] }), "/d/n.html"),
      { kind: "page", model: { text: "a" + O, objects: [img(P, 2, 3)] }, stage: ".import.Ab12Cd" });
check("import ok but not a page this wrote: text, and the staged pictures are dropped",
      N.parseImport("ok .import.Ab12Cd\n<html>hi</html>\n", "/d/n.html"), { kind: "text", stage: ".import.Ab12Cd" });
check("import ok naming no stage, or a stage outside the image directory: refused",
      [N.parseImport("ok\n" + N.pageSkeleton({ text: "a", objects: [] }), "/d/n.html").kind,
       N.parseImport("ok ../../x\n" + N.pageSkeleton({ text: "a", objects: [] }), "/d/n.html").kind], ["refuse", "refuse"]);
check("an imported page with more than 1 MB of text is refused (its pictures dropped)",
      N.parseImport("ok .import.Ab12Cd\n" + N.pageSkeleton({ text: "x".repeat(N.TEXT_CAP + 1), objects: [] }), "/d/n.html"),
      { kind: "refuse", reason: "n.html has more than 1 MB of text. The notepad opens up to 1 MB.", stage: ".import.Ab12Cd" });
const many = { text: O.repeat(N.PICTURE_CAP + 1), objects: Array.from({ length: N.PICTURE_CAP + 1 }, () => img(P, 1, 1)) };
check("an imported page with more than 200 pictures is refused",
      N.parseImport("ok .import.Ab12Cd\n" + N.pageSkeleton(many), "/d/n.html").kind, "refuse");
check("the helper's own count refusal", N.parseImport("many 201\n", "/d/n.html").reason, "n.html has more than 200 pictures. A note holds up to 200.");
check("the helper's size refusal", N.parseImport("toobig 300000000\n", "/d/n.html").kind, "refuse");
check("a page bigger than every picture's base64 plus the text is refused before it is read",
      [N.openDecision("/d/n.html", probe("file " + (N.PAGE_FILE_CAP + 1) + " 0")).action, N.openDecision("/d/n.html", probe("file " + N.PAGE_FILE_CAP + " 0")).action],
      ["refuse", "page"]);
check("the page cap is 100 MB of pictures as base64 plus 4 MB of text", N.PAGE_FILE_CAP, 139810136 + 4194304);
check("a picture declared wider or taller than 16384 is not in a page this wrote",
      N.parsePageSkeleton(N.pageSkeleton({ text: O, objects: [img(P, 1, 1)] }).replace('height="1"', 'height="999999"')), null);
check("a note takes a 200th picture, not a 201st", [N.pictureCapCheck(199).ok, N.pictureCapCheck(200).ok], [true, false]);
check("a U+FFFC that is not a placeholder is left out and takes no id",
      N.fromEditor("a" + O + "b" + O + "c", [7], { 7: img(P, 1, 1) }, { 0: true }), { text: "ab" + O + "c", objects: [img(P, 1, 1)] });
check("import foreign: text", N.parseImport("foreign\n", "/d/n.html").kind, "text");
check("import of a picture over the cap: refused, with its size",
      N.parseImport("big 22020096\n", "/d/n.html").reason, "A picture in n.html is 21 MB. The limit is 20 MB a picture.");
check("import over the total cap: refused", N.parseImport("total 104857601\n", "/d/n.html").kind, "refuse");
check("import of a damaged picture: refused, saying so", N.parseImport("bad\n", "/d/n.html").reason,
      "A picture in n.html is damaged, so the page was not opened.");
check("the caps: 20 MB a picture, 100 MB of pictures, 4 MB of text",
      [N.IMAGE_CAP, N.IMPORT_CAP, N.PAGE_TEXT_CAP], [20971520, 104857600, 4194304]);

check("Save offers .html for a note with pictures", N.saveExt({ text: O, objects: [img(P, 1, 1)] }), "html");
check("…and .txt for one without", N.saveExt({ text: "a" + O, objects: [chip("/a")] }), "txt");
check("default name", N.defaultFileName(new Date(2026, 11, 5), "html"), "note-2026-12-05.html");
check("the offered name follows the note: .txt becomes .html with pictures",
      N.offerName("/d/note.txt", { text: O, objects: [img(P, 1, 1)] }), "/d/note.html");
check("…and .html becomes .txt without", N.offerName("/d/note.html", { text: "a", objects: [] }), "/d/note.txt");
check("…and another extension the user chose stays", N.offerName("/d/note.md", { text: O, objects: [img(P, 1, 1)] }), "/d/note.md");
check("a .txt name for a note with pictures writes text and says pictures are left out",
      N.saveFormat("/d/x.txt", { text: O, objects: [img(P, 1, 1)] }), { format: "text", dropsPictures: true });
check("a .htm name writes a page", N.saveFormat("/d/x.HTM", { text: O, objects: [img(P, 1, 1)] }).format, "page");
check("text saved without its pictures is not everything (Open will ask)",
      N.savedEverything({ text: O, objects: [img(P, 1, 1)] }, "text"), false);
check("text with nothing else in it is everything", N.savedEverything({ text: "a", objects: [] }, "text"), true);
check("a page with its pictures is everything", N.savedEverything({ text: O, objects: [img(P, 1, 1)] }, "page"), true);
check("a page with a file chip is not (the chip comes back as text)",
      N.savedEverything({ text: O, objects: [chip("/a")] }, "page"), false);
check("save answers", [N.parseSaved("ok 12\n"), N.parseSaved("exists\n").exists, N.parseSaved("error Permission denied\n").reason],
      [{ ok: true, exists: false, bytes: 12, reason: "" }, true, "Permission denied"]);

// ── The saved note: reading, writing, collecting ────────────────────────────
check("read-state: a new note", N.parseReadState("missing 0 0\n"), { kind: "missing", copies: 0, pictures: 0, raw: "", reason: "" });
check("read-state: no note, but stored pictures, counted", N.parseReadState("missing 1 3\n"), { kind: "missing", copies: 1, pictures: 3, raw: "", reason: "" });
check("read-state: the file", N.parseReadState("ok 2\n{\"a\":1}\n"), { kind: "ok", copies: 2, pictures: 0, raw: "{\"a\":1}\n", reason: "" });
check("read-state: an error is not an empty note",
      N.parseReadState("error Permission denied\n"), { kind: "error", copies: 0, pictures: 0, raw: "", reason: "Permission denied" });
// ── Before a power action ─────────────────────────────────────────────────
{
    // A harness for gate(): the cap is a function the test fires by hand.
    const run = (start, armThrows) => {
        const log = [];
        let cap = null;
        N.gate(start, () => log.push("action"), (go) => { if (armThrows) throw new Error("no timer"); cap = go; });
        return { log, cap: () => cap && cap() };
    };
    let h = run(() => { throw new Error("flush threw"); });
    check("a flush that throws still runs the power action, once", [h.log, (h.cap(), h.log)], [["action"], ["action"]]);
    h = run(() => true);
    check("a write that never finishes holds the action only until the cap", [h.log.slice(), (h.cap(), h.log)], [[], ["action"]]);
    let done = null;
    h = run((d) => { done = d; return true; });
    done();
    check("a write that finishes runs the action then, and the cap later does not run it again", (h.cap(), done(), h.log), ["action"]);
    h = run(() => false);
    check("nothing to write runs the action at once", h.log, ["action"]);
    h = run((d) => { d(); return true; });
    check("a write that finishes at once runs it once", (h.cap(), h.log), ["action"]);
    h = run(() => true, true);
    check("no cap to set up runs the action at once", h.log, ["action"]);
}
check("the generation is read with spaces around the colon, as another tool writes it",
      N.fileGen('{"version": 1, "gen": 1000, "note": {}}'), 1000);
check("the generation is read from a file that did not parse",
      [N.fileGen('{"version":1,"gen":12,"note":{"te'), N.fileGen("not json"), N.fileGen(""), N.fileGen('{"x":"' + "a".repeat(70) + '","gen":5}')], [12, 0, 0, 0]);
check("Delete names how many copies, and asks first",
      [N.discardLabel(1), N.discardLabel(3), N.discardQuestion(3)],
      ["Delete copy", "Delete 3 copies", "Delete all 3 kept copies? They cannot be brought back."]);
check("the kept notice says why, and that the newest 5 are kept",
      [N.keptNotice(1, "trimmed", 0).indexOf("Part of the saved note could not be read") === 0,
       N.keptNotice(1, "pictures", 2).indexOf("There was no saved note, but 2 stored pictures were found.") === 0,
       N.keptNotice(2, "", 0).indexOf("2 copies of earlier notes are kept beside this one (the newest 5 are kept).") === 0],
      [true, true, true]);
check("read-state: garbage is an error, never a note", N.parseReadState("").kind, "error");
check("garbage collection only after a clean version-1 read with no kept copy",
      [N.gcAllowed("ok", 0, true), N.gcAllowed("ok", 0, false), N.gcAllowed("ok", 1, true), N.gcAllowed("corrupt", 0, true),
       N.gcAllowed("missing", 0, true), N.gcAllowed("error", 0, true), N.gcAllowed("newer", 0, true), N.gcAllowed("ok", 0)],
      [true, false, false, false, false, false, false, false]);
check("listing with times", N.parseListing("1700000000.25 " + P + "\n1700000100 notes.txt\n"),
      [{ name: P, mtime: 1700000000 }, { name: "notes.txt", mtime: 1700000100 }]);
check("a picture stored since the listing began is not collected",
      N.gcVictims([{ name: P, mtime: 100 }, { name: Q, mtime: 200 }], [], 150), [P]);
check("retry after 1, 2, 4… seconds, at most 30", [1, 2, 3, 6, 9].map(N.retryDelay), [1000, 2000, 4000, 30000, 30000]);
check("object ids are read again after a replace even when the count is the same",
      [N.needIds(2, 2, true), N.needIds(2, 3, false), N.needIds(2, 2, false)], [true, true, false]);
check("pasted text over 1 MB is refused, saying how big", N.pasteTextCheck(2097152),
      { ok: false, reason: "That text is 2 MB. The notepad pastes up to 1 MB at a time." });

console.log(`\nnotepad-test: passed=${passed} failed=${failed}`);
process.exit(failed === 0 ? 0 : 1);
