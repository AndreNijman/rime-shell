#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  notepad-helper-test.js — src/scripts/notepad.sh, the notepad's file work.
//
//      node tests/notepad-helper-test.js
//
//  Runs the shipped helper with bash in a temporary directory. Needs bash and
//  coreutils, nothing graphical, so it runs in CI where the headless run
//  (run-notepad-test.sh) skips. The page skeletons come from
//  src/services/notepad.js, the same function the pad calls.
//
//    * Save with pictures: one page, the pictures' own bytes as data URIs,
//      read back by import-html to the same skeleton and byte-identical
//      stored pictures;
//    * a new file is created exclusively (a second save answers "exists"),
//      a replace is atomic, the mode is what the umask gives, or 0600 for
//      the state file;
//    * import refuses, before decoding, a picture over the cap or pictures
//      over the total, and refuses malformed data, a type that is not a
//      picture and bytes that are not one; a page that does not start with
//      the notepad's own head, or that already holds a marker line, is
//      foreign; a refusal leaves nothing behind;
//    * keep-unreadable never writes over an earlier copy; read-state tells a
//      missing note from one that cannot be read.
// ─────────────────────────────────────────────────────────────────────────────
"use strict";

const cp = require("child_process");
const fs = require("fs");
const os = require("os");
const path = require("path");
const N = require(path.join(__dirname, "..", "src", "services", "notepad.js"));
const helper = path.join(__dirname, "..", "src", "scripts", "notepad.sh");

let failed = 0, passed = 0;
function check(name, got, want) {
    if (JSON.stringify(got) === JSON.stringify(want)) { passed++; console.log(`ok   ${name}`); }
    else { failed++; console.error(`FAIL ${name}\n  got:  ${JSON.stringify(got)}\n  want: ${JSON.stringify(want)}`); }
}
function truthy(name, v) { check(name, !!v, true); }

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "notepad-helper-"));
process.on("exit", () => fs.rmSync(tmp, { recursive: true, force: true }));
const images = path.join(tmp, "images");
fs.mkdirSync(images);

// run(args, stdin, umask): the helper's stdout.
function run(args, input, umask) {
    const r = cp.spawnSync("bash", ["-c", `umask ${umask || "022"}; exec bash "$0" "$@"`, helper, ...args],
                           { input: input || "", encoding: "latin1" });
    return r.stdout;
}

// A real PNG, and a second picture as a JPEG's first bytes.
function png(w, h, rgb) {
    const zlib = require("zlib");
    const crc = (buf) => { let c, t = []; for (let n = 0; n < 256; n++) { c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; }
        let x = 0xffffffff; for (const b of buf) x = t[(x ^ b) & 0xff] ^ (x >>> 8); return (x ^ 0xffffffff) >>> 0; };
    const chunk = (type, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
        const td = Buffer.concat([Buffer.from(type), data]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([len, td, c]); };
    const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 2;
    const row = Buffer.concat([Buffer.from([0]), Buffer.alloc(w * 3).map((_, i) => rgb[i % 3])]);
    const raw = Buffer.concat(Array.from({ length: h }, () => row));
    return Buffer.concat([Buffer.from("\x89PNG\r\n\x1a\n", "latin1"), chunk("IHDR", ihdr), chunk("IDAT", zlib.deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
}
const sha = (b) => require("crypto").createHash("sha256").update(b).digest("hex");
const pic1 = png(5, 4, [200, 30, 30]);
const pic2 = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.from("JFIF\0 a jpeg's start, enough for its magic")]);
const n1 = sha(pic1) + ".png", n2 = sha(pic2) + ".jpg";
fs.writeFileSync(path.join(images, n1), pic1);
fs.writeFileSync(path.join(images, n2), pic2);

const O = N.OBJ;
const model = { text: O + "Shopping <list> & \"things\" 'n' stuff\n  indented\n" + O + " end " + O,
                objects: [{ type: "image", file: n1, w: 5, h: 4 }, { type: "image", file: n2, w: 9, h: 9 },
                          { type: "image", file: n1, w: 5, h: 4 }] };
const skel = N.pageSkeleton(model);

// ── Save ─────────────────────────────────────────────────────────────────────
const page = path.join(tmp, "out", "note.html");
fs.mkdirSync(path.dirname(page));
const first = run(["save-html", images, page, "new"], skel, "027");
check("save-html writes the page", N.parseSaved(first).ok, true);
const html = fs.readFileSync(page, "latin1");
const uris = [...html.matchAll(/^src="data:(image\/[a-z]+);base64,([A-Za-z0-9+/=]*)"$/gm)];
check("one data URI per picture, in order, with its type",
      uris.map((m) => m[1]), ["image/png", "image/jpeg", "image/png"]);
check("each is the stored picture's own bytes, not re-encoded",
      uris.map((m) => Buffer.from(m[2], "base64").equals(m[1] === "image/png" ? pic1 : pic2)), [true, true, true]);
check("the page's size is what save answered", N.parseSaved(first).bytes, Buffer.byteLength(html, "latin1"));
check("the page has the mode the umask gives (027 → 640)", (fs.statSync(page).mode & 0o777).toString(8), "640");
truthy("nothing in the page reaches outside it", !/https?:|<script|<link|url\(|@import/i.test(html));
check("a second save to a new name that exists answers 'exists' and writes nothing",
      [run(["save-html", images, page, "new"], skel).trim(), fs.readFileSync(page, "latin1") === html], ["exists", true]);
fs.writeFileSync(page, "old");
check("replace writes it", [N.parseSaved(run(["save-html", images, page, "replace"], skel)).ok, fs.readFileSync(page, "latin1") === html], [true, true]);
check("…leaving no temporary file", fs.readdirSync(path.dirname(page)), ["note.html"]);
const stateFile = path.join(tmp, "out", "notepad.json");
run(["save-text", stateFile, "replace", "600"], "{\"a\":1}\n");
run(["save-text", stateFile, "replace", "600"], "{\"a\":2}\n");
check("the state file is written whole and 0600, write after write",
      [fs.readFileSync(stateFile, "utf8"), (fs.statSync(stateFile).mode & 0o777).toString(8)], ["{\"a\":2}\n", "600"]);
const missingName = N.pageSkeleton({ text: O, objects: [{ type: "image", file: "f".repeat(64) + ".png", w: 1, h: 1 }] });
check("a picture that is not stored fails the save, leaving nothing",
      [N.parseSaved(run(["save-html", images, path.join(tmp, "out", "gone.html"), "new"], missingName)).ok,
       fs.existsSync(path.join(tmp, "out", "gone.html"))], [false, false]);
// A marker line whose name is not a stored picture's never reaches the shell
// the helper runs base64 in.
const pwned = path.join(images, "PWNED");
const hostile = missingName.replace(/^<@img [^>]*>$/m, "<@img $(touch PWNED)" + "0".repeat(50) + ".png>")
                           .concat("<@img " + "a".repeat(63) + ";touch PWNED;.png>\n");
run(["save-html", images, path.join(tmp, "out", "hostile.html"), "new"], hostile);
check("a marker with shell in its name runs nothing", fs.existsSync(pwned), false);
if (process.getuid && process.getuid() !== 0) {
    const ro = path.join(tmp, "ro");
    fs.mkdirSync(ro, { mode: 0o500 });
    const r = N.parseSaved(run(["save-text", path.join(ro, "n.json"), "replace", "600"], "x"));
    check("a folder that cannot be written answers error with the reason", [r.ok, /Permission denied/.test(r.reason)], [false, true]);
}

// ── Open ─────────────────────────────────────────────────────────────────────
const back = path.join(tmp, "back");
fs.mkdirSync(back);
const imp = (file, cap, total, dir) => run(["import-html", dir || back, file, String(cap || N.IMAGE_CAP),
                                            String(total || N.IMPORT_CAP), String(N.PAGE_TEXT_CAP)]);
const res = N.parseImport(imp(page), page);
check("import-html reads the page back to the same note", res, { kind: "page", model: model });
check("…and stores each picture under its sha256, byte for byte",
      [fs.readFileSync(path.join(back, n1)).equals(pic1), fs.readFileSync(path.join(back, n2)).equals(pic2)], [true, true]);
check("…and nothing else", fs.readdirSync(back).sort(), [n1, n2].sort());

const variant = (name, f) => { const p = path.join(tmp, name); fs.writeFileSync(p, f(html), "latin1"); return p; };
const dir2 = () => { const d = fs.mkdtempSync(path.join(tmp, "imp-")); return d; };
let d;
d = dir2();
check("a picture over the cap is refused before it is decoded, with its estimated size",
      [imp(page, 20, 0, d).split(" ")[0], fs.readdirSync(d)], ["big", []]);
d = dir2();
check("pictures over the total are refused", [imp(page, 0, 120, d).split(" ")[0], fs.readdirSync(d)], ["total", []]);
d = dir2();
check("a character outside base64 is refused",
      [imp(variant("bad1.html", (h) => h.replace(/base64,(.)/, "base64,$1<")), 0, 0, d).trim(), fs.readdirSync(d)], ["bad", []]);
d = dir2();
check("a type that is not a picture is refused",
      [imp(variant("bad2.html", (h) => h.replace("data:image/png;", "data:text/html;")), 0, 0, d).trim(), fs.readdirSync(d)], ["bad", []]);
d = dir2();
const notPic = Buffer.from("<script>alert(1)</script>").toString("base64");
check("bytes that are not a picture are refused",
      [imp(variant("bad3.html", (h) => h.replace(/^src="data:image\/png;base64,[^"]*"$/m, `src="data:image/png;base64,${notPic}"`)), 0, 0, d).trim(),
       fs.readdirSync(d)], ["bad", []]);
d = dir2();
check("an outside reference is not a data line: kept in the skeleton, which notepad.js then refuses",
      N.parseImport(imp(variant("ext.html", (h) => h.replace(/^src="data:image\/png;base64,[^"]*"$/m, 'src="https://example.invalid/a.png"')), 0, 0, d), "x").kind,
      "text");
check("a page with a script passes the helper but notepad.js does not take it for one",
      N.parseImport(imp(variant("script.html", (h) => h.replace('<div class="note">', '<div class="note"><script>alert(1)</script>')), 0, 0, dir2()), "x").kind,
      "text");
check("another program's page is foreign", imp(variant("foreign.html", (h) => h.replace("rime-notepad 1", "SomeEditor"))).trim(), "foreign");
check("a page already holding a marker line is foreign",
      imp(variant("marker.html", (h) => h.replace('<div class="note">', '<div class="note">\n<@img ' + n1 + ">\n"))).trim(), "foreign");
check("a missing page", imp(path.join(tmp, "nope.html")).trim(), "missing");
check("no work directory is left behind", fs.readdirSync(back).filter((n) => n.startsWith(".")), []);

// ── The saved note ───────────────────────────────────────────────────────────
const sd = path.join(tmp, "state");
const sf = path.join(sd, "notepad.json");
check("read-state of no note: missing, and the folder is made 0700",
      [run(["read-state", sd, sf]).trim(), (fs.statSync(sd).mode & 0o777).toString(8)], ["missing 0", "700"]);
fs.writeFileSync(sf, "{\"x\":1}", { mode: 0o644 });
check("read-state of a note: ok and its bytes, and it is made 0600",
      [run(["read-state", sd, sf]), (fs.statSync(sf).mode & 0o777).toString(8)], ["ok 0\n{\"x\":1}", "600"]);
fs.writeFileSync(sf, Buffer.from([0x7b, 0xff, 0x00, 0x22]));
const k1 = run(["keep-unreadable", sf]).trim().split(" ");
const k2 = run(["keep-unreadable", sf]).trim().split(" ");
check("keep-unreadable copies byte for byte", [k1[0], fs.readFileSync(path.join(sd, k1[1])).equals(fs.readFileSync(sf))], ["ok", true]);
check("…and a second copy gets a new name, the first untouched", [k2[0], k2[1] !== k1[1], fs.readFileSync(path.join(sd, k1[1])).equals(fs.readFileSync(sf))],
      ["ok", true, true]);
check("…both 0600", [k1[1], k2[1]].map((n) => (fs.statSync(path.join(sd, n)).mode & 0o777).toString(8)), ["600", "600"]);
check("read-state counts the kept copies", run(["read-state", sd, sf]).split("\n")[0], "ok 2");
if (process.getuid && process.getuid() !== 0) {
    fs.chmodSync(sf, 0);
    check("a note that cannot be read is an error, not a missing note", N.parseReadState(run(["read-state", sd, sf])),
          { kind: "error", copies: 0, raw: "", reason: "Permission denied" });
    fs.chmodSync(sf, 0o600);
}

console.log(`\nnotepad-helper-test: passed=${passed} failed=${failed}`);
process.exit(failed === 0 ? 0 : 1);
