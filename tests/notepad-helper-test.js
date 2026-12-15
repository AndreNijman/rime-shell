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
const imp = (file, cap, total, dir, tcap, maxpics) => run(["import-html", dir || back, file, String(cap || N.IMAGE_CAP),
                                            String(total || N.IMPORT_CAP), String(tcap || N.PAGE_TEXT_CAP), String(maxpics || N.PICTURE_CAP)]);
const res = N.parseImport(imp(page), page);
check("import-html reads the page back to the same note", [res.kind, res.model], ["page", model]);
check("…with its pictures staged, nothing stored yet", fs.readdirSync(back), [res.stage]);
check("import-commit stores each picture under its sha256, byte for byte",
      [run(["import-commit", back, res.stage]).trim(),
       fs.readFileSync(path.join(back, n1)).equals(pic1), fs.readFileSync(path.join(back, n2)).equals(pic2)], ["ok", true, true]);
check("…and leaves nothing else", fs.readdirSync(back).sort(), [n1, n2].sort());
const dropped = N.parseImport(imp(page, 0, 0, fs.mkdtempSync(path.join(tmp, "imp-"))), page);
check("import-drop in a folder that does not hold the stage refuses", run(["import-drop", path.join(tmp, "nope"), dropped.stage]).trim(), "error");
check("import-commit and import-drop refuse a stage that is not one",
      [run(["import-commit", back, "../back"]).trim(), run(["import-drop", back, ".import.x/../.."]).trim()], ["error", "error"]);

const variant = (name, f) => { const p = path.join(tmp, name); fs.writeFileSync(p, f(html), "latin1"); return p; };
const dir2 = () => { const d = fs.mkdtempSync(path.join(tmp, "imp-")); return d; };
let d;
d = dir2();
const st2 = N.parseImport(imp(page, 0, 0, d), page);
check("import-drop leaves the folder as it was", [run(["import-drop", d, st2.stage]).trim(), fs.readdirSync(d)], ["ok", []]);
d = dir2();
check("a picture over the cap is refused before it is decoded, with its estimated size",
      [imp(page, 20, 0, d).split(" ")[0], fs.readdirSync(d)], ["big", []]);
d = dir2();
check("pictures over the total are refused", [imp(page, 0, 120, d).split(" ")[0], fs.readdirSync(d)], ["total", []]);
d = dir2();
check("a page bigger than its caps allow is refused by its size, before it is read",
      [imp(page, 0, 30, d, 40).split(" ")[0], fs.readdirSync(d)], ["toobig", []]);
d = dir2();
check("more pictures than a note holds are refused as they are counted",
      [imp(page, 0, 0, d, 0, 2).trim(), fs.readdirSync(d)], ["many 3", []]);
d = dir2();
check("text over the skeleton cap is refused as it is written, not after",
      [imp(page, 0, 0, d, 300).split(" ")[0], fs.readdirSync(d)], ["long", []]);
d = dir2();
const flat = path.join(tmp, "flat.html");
{
    // 100 MB with no line break, under a 150 MB address-space limit: a
    // `head -n 5` of it holds the whole file in the shell (394 MB measured)
    // and dies; the bounded read answers.
    const fd = fs.openSync(flat, "w");
    const chunk = Buffer.alloc(1024 * 1024, 0x78);
    for (let i = 0; i < 100; i++) fs.writeSync(fd, chunk);
    fs.closeSync(fd);
    const r = cp.spawnSync("bash", ["-c", 'ulimit -v 150000; exec bash "$0" "$@"', helper, "import-html", d, flat,
                                    String(N.IMAGE_CAP), String(N.IMPORT_CAP), String(N.PAGE_TEXT_CAP), String(N.PICTURE_CAP)],
                           { encoding: "latin1", env: Object.assign({}, process.env, { LC_ALL: "C" }) });
    check("a file with no line break is read only as far as its head (100 MB, under a 150 MB limit)",
          [r.stdout.trim(), fs.readdirSync(d)], ["foreign", []]);
    fs.rmSync(flat);
}
d = dir2();
check("a character outside base64 is refused",
      [imp(variant("bad1.html", (h) => h.replace(/base64,(.)/, "base64,$1<")), 0, 0, d).trim(), fs.readdirSync(d)], ["bad", []]);
d = dir2();
check("a type that is not a picture is refused",
      [imp(variant("bad2.html", (h) => h.replace("data:image/png;", "data:text/html;")), 0, 0, d).trim(), fs.readdirSync(d)], ["bad", []]);
d = dir2();
const notPic = Buffer.from("<script>alert(1)</script>").toString("base64");
check("bytes that are not a picture are refused, and the good pictures before them are not kept",
      [imp(variant("bad3.html", (h) => h.replace(/^(src="data:image\/png;base64,[^"]*")$([\s\S]*?)^src="data:image\/png;base64,[^"]*"$/m, `$1$2src="data:image/png;base64,${notPic}"`)), 0, 0, d).trim(),
       fs.readdirSync(d)], ["bad", []]);
d = dir2();
const jpegAsPng = variant("liar.html", (h) => h.replace("data:image/jpeg;", "data:image/png;"));
const lied = N.parseImport(imp(jpegAsPng, 0, 0, d), "x");
check("a picture is staged under the extension its bytes give, not the declared type",
      [lied.kind, lied.model && lied.model.objects[1].file], ["page", n2]);
run(["import-drop", d, lied.stage]);
d = dir2();
const ext = N.parseImport(imp(variant("ext.html", (h) => h.replace(/^src="data:image\/png;base64,[^"]*"$/m, 'src="https://example.invalid/a.png"')), 0, 0, d), "x");
check("an outside reference is not a data line: kept in the skeleton, which notepad.js then refuses", ext.kind, "text");
check("…and its staged pictures are dropped, not stored", [run(["import-drop", d, ext.stage]).trim(), fs.readdirSync(d)], ["ok", []]);
check("a page with a script passes the helper but notepad.js does not take it for one",
      N.parseImport(imp(variant("script.html", (h) => h.replace('<div class="note">', '<div class="note"><script>alert(1)</script>')), 0, 0, dir2()), "x").kind,
      "text");
check("another program's page is foreign", imp(variant("foreign.html", (h) => h.replace("rime-notepad 1", "SomeEditor"))).trim(), "foreign");
check("a page already holding a marker line is foreign",
      imp(variant("marker.html", (h) => h.replace('<div class="note">', '<div class="note">\n<@img ' + n1 + ">\n"))).trim(), "foreign");
check("a missing page", imp(path.join(tmp, "nope.html")).trim(), "missing");
check("no work directory is left behind by a refusal", fs.readdirSync(back).filter((n) => n.startsWith(".")), []);
d = dir2();
fs.mkdirSync(path.join(d, ".import.Old123"));
fs.utimesSync(path.join(d, ".import.Old123"), new Date(Date.now() - 2 * 3600e3), new Date(Date.now() - 2 * 3600e3));
const st3 = N.parseImport(imp(page, 0, 0, d), page);
check("an import that never finished is cleaned up by the next one after an hour", fs.readdirSync(d), [st3.stage]);

// ── Pictures by their bytes ─────────────────────────────────────────────────
const sdir = path.join(tmp, "store");
const jpgNamedPng = path.join(tmp, "photo.png");
fs.writeFileSync(jpgNamedPng, pic2);
check("store keeps a JPEG named .png under .jpg", run(["store", sdir, jpgNamedPng, String(N.IMAGE_CAP)]).trim().split(" ").slice(0, 2), ["image", n2]);
const textNamedPng = path.join(tmp, "notes.png");
fs.writeFileSync(textNamedPng, "not a picture\n");
check("store refuses a file that is not a picture by its bytes", [run(["store", sdir, textNamedPng, String(N.IMAGE_CAP)]).trim(),
      N.parseStored("notimage").reason], ["notimage", "That file is not a picture, whatever its name says."]);
check("…and leaves nothing behind", fs.readdirSync(sdir), [n2]);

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

for (let i = 0; i < 6; i++) run(["keep-unreadable", sf]);
const kept = () => fs.readdirSync(sd).filter((n) => n.startsWith("notepad.json.unreadable-")).sort();
check("only the newest 5 kept copies stay", kept().length, 5);
check("discard-unreadable deletes them all", [run(["discard-unreadable", sf]).trim(), kept()], ["ok 5", []]);
if (process.getuid && process.getuid() !== 0) {
    fs.chmodSync(sf, 0);
    check("a copy that fails leaves no file behind to count as a kept note",
          [run(["keep-unreadable", sf]).trim(), kept(), run(["read-state", sd, sf]).split("\n")[0].split(" ")[0]], ["error", [], "error"]);
    fs.chmodSync(sf, 0o600);
}

// ── Writing over what is there ──────────────────────────────────────────────
const wd = path.join(tmp, "write");
fs.mkdirSync(wd);
const real = path.join(wd, "real.txt"), link = path.join(wd, "link.txt");
fs.writeFileSync(real, "old", { mode: 0o640 });
fs.chmodSync(real, 0o640);
fs.symlinkSync("real.txt", link);
check("replace through a symlink writes the file it names and keeps the link",
      [N.parseSaved(run(["save-text", link, "replace"], "new")).ok, fs.lstatSync(link).isSymbolicLink(), fs.readFileSync(real, "utf8")], [true, true, "new"]);
check("replace keeps the replaced file's mode (640), not the umask's", (fs.statSync(real).mode & 0o777).toString(8), "640");
check("…and leaves no temporary file", fs.readdirSync(wd).sort(), ["link.txt", "real.txt"]);
const noPics = path.join(tmp, "nopics");
check("a page with no pictures saves when the picture folder has never existed",
      N.parseSaved(run(["save-html", noPics, path.join(wd, "x.html"), "new"], N.pageSkeleton({ text: "hello", objects: [] }))).ok, true);
{
    // Killed while it waits for its input: no temporary file stays.
    const child = cp.spawn("bash", [helper, "save-text", path.join(wd, "slow.txt"), "replace"], { stdio: ["pipe", "ignore", "ignore"] });
    child.stdin.write("partial");
    const deadline = Date.now() + 3000;
    while (!fs.readdirSync(wd).some((n) => n.startsWith(".slow.txt.")) && Date.now() < deadline) cp.spawnSync("sleep", ["0.05"]);
    const sawTemp = fs.readdirSync(wd).some((n) => n.startsWith(".slow.txt."));
    child.kill("SIGTERM");
    const until = Date.now() + 3000;
    while (child.exitCode === null && child.signalCode === null && Date.now() < until) cp.spawnSync("sleep", ["0.05"]);
    cp.spawnSync("sleep", ["0.3"]);
    check("a helper killed mid-write leaves no temporary file (and no file)",
          [sawTemp, fs.readdirSync(wd).filter((n) => n.includes("slow"))], [true, []]);
}
// The shell's synchronous write as it quits can land while a helper write
// of the state is still running. `state` mode leaves that newer file alone;
// plain replace (the control) writes its older text over it.
function raced(mode) {
    const out = path.join(wd, "race-" + mode + ".json"), said = path.join(wd, "race-" + mode + ".out");
    fs.writeFileSync(out, "first");
    const fd = fs.openSync(said, "w");
    cp.spawn("bash", ["-c", '{ printf stale; sleep 1; } | bash "$0" save-text "$1" "$2" 600', helper, out, mode],
             { stdio: ["ignore", fd, "ignore"], detached: false });
    fs.closeSync(fd);
    const prefix = ".race-" + mode + ".json.";
    let deadline = Date.now() + 3000;
    while (!fs.readdirSync(wd).some((x) => x.startsWith(prefix)) && Date.now() < deadline) cp.spawnSync("sleep", ["0.02"]);
    fs.writeFileSync(out + ".sync", "newer");
    fs.renameSync(out + ".sync", out);
    deadline = Date.now() + 5000;
    while (fs.readFileSync(said, "utf8") === "" && Date.now() < deadline) cp.spawnSync("sleep", ["0.05"]);
    return [fs.readFileSync(said, "utf8").trim(), fs.readFileSync(out, "utf8"), fs.readdirSync(wd).filter((x) => x.startsWith(prefix))];
}
check("a state write that a newer file replaced while it ran leaves the newer file (superseded)",
      raced("state"), ["superseded", "newer", []]);
check("…where plain replace writes its older text over it (the control)", raced("replace"), ["ok 5", "stale", []]);
check("parseSaved reads superseded as neither written nor failed",
      N.parseSaved("superseded\n"), { ok: false, exists: false, superseded: true, bytes: 0, reason: "" });
if (cp.spawnSync("strace", ["-V"]).status === 0) {
    const r = cp.spawnSync("strace", ["-f", "-e", "trace=fsync,fdatasync,rename,renameat,renameat2", "-o", path.join(tmp, "trace"),
                                      "bash", helper, "save-text", path.join(wd, "synced.txt"), "replace", "600"], { input: "x" });
    const tr = fs.readFileSync(path.join(tmp, "trace"), "utf8").split("\n").map((l) => l.replace(/^\d+\s+/, ""));
    const iRename = tr.findIndex((l) => /^rename/.test(l));
    check("the temporary file is flushed before the rename, and the folder after",
          [r.status, tr.slice(0, iRename).some((l) => /^f(data)?sync/.test(l)), tr.slice(iRename).some((l) => /^f(data)?sync/.test(l))], [0, true, true]);
} else console.log("skip the fsync order is not checked: no strace");

console.log(`\nnotepad-helper-test: passed=${passed} failed=${failed}`);
process.exit(failed === 0 ? 0 : 1);
