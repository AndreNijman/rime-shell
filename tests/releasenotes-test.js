// The "What's in this update" window's words: src/services/releasenotes.js.
//     node tests/releasenotes-test.js
"use strict";
const path = require("path");
const R = require(path.join(__dirname, "..", "src", "services", "releasenotes.js"));
let passed = 0, failed = 0;
function eq(got, want, name) {
    if (JSON.stringify(got) === JSON.stringify(want)) { passed++; return; }
    failed++; console.log("  FAIL " + name + "\n       got  " + JSON.stringify(got) + "\n       want " + JSON.stringify(want));
}
const change = (title, kind, summary, area) => ({ area: area || "shell", kind: kind || "new", title, summary: summary || "" });
const rel = (id, more) => Object.assign({ id, title: "Title " + id, date: "2026-12-30", maintenance: false, summary: "", changes: [change("A " + id), change("B " + id, "fixed", "Why")] }, more);
const file = (...r) => JSON.stringify({ schema: 1, releases: r });

// ── Reading ──
const N = R.parse(file(rel("2026.12.30"), rel("2026.12.30.2"), rel("2026.12.29"), rel("2026.12.31", { maintenance: true, changes: [] }), rel("2027.01.02.10"), rel("2027.01.02.9")));
eq(R.ids(N), ["2027.01.02.10", "2027.01.02.9", "2026.12.31", "2026.12.30.2", "2026.12.30", "2026.12.29"], "newest first, by number and not by letter");
for (const bad of ["", "not json", "null", "[]", "{}", '{"schema":2,"releases":[]}', '{"schema":1,"releases":{}}']) eq(R.parse(bad), {}, "not notes: " + bad);
eq(R.ids(R.parse(file(null, 3, { id: "latest" }, { id: "../etc" }, { id: "2026.12.30.1" }, rel("2026.12.30")))), ["2026.12.30"], "entries that are not releases are left out");
const odd = R.release({ id: "2026.12.30", title: 7, date: "soon", changes: [change("x", "odd", "y", "mars"), change(""), null, { title: "a\u0007b\tc" }] });
eq([odd.title, odd.date, odd.changes.map(c => [c.area, c.kind, c.title])], ["", "", [["system", "improved", "x"], ["system", "improved", "a b c"]]], "odd fields become plain ones");
const long = R.release(rel("2026.12.30", { summary: "x".repeat(9000), changes: Array.from({ length: 500 }, (_, i) => change("t" + i)) }));
eq([long.summary.length, long.changes.length], [2000, 80], "the sizes are bounded");
eq(R.serialize(R.parse(R.serialize(N))), R.serialize(N), "written and read back it is the same");

// ── Two sources ──
const two = R.merge(R.parse(file(rel("2026.12.30", { title: "fetched" }), rel("2026.12.28"))), R.parse(file(rel("2026.12.30", { title: "shipped" }))));
eq([two["2026.12.30"].title, R.ids(two)], ["shipped", ["2026.12.30", "2026.12.28"]], "the update's own notes win, the rest is kept");
const many = {}; for (let i = 2; i < 200; i++) many["2026.12.30." + i] = rel("2026.12.30." + i);
eq([R.ids(R.merge(many, {})).length, R.ids(R.merge(many, {}))[0]], [60, "2026.12.30.199"], "only so many are kept, the newest");

// ── Which ones a page shows ──
eq(R.between(N, "2027.01.02.9", "2026.12.30"), ["2027.01.02.9", "2026.12.30.2"], "the update and everything after the one running, without builds that changed nothing");
eq(R.between(N, "2027.01.02.9", ""), ["2027.01.02.9"], "from nowhere: that release alone");
eq(R.between(N, "2026.12.31", "2026.12.30.2"), ["2026.12.31"], "a build that changed nothing is shown when it is the one asked for");
eq(R.between(N, "", ""), ["2027.01.02.10", "2027.01.02.9", "2026.12.30.2", "2026.12.30", "2026.12.29"], "no release named: the latest");
eq([R.has(N, "2026.12.30"), R.has(N, "2026.12.01"), R.has(N, ""), R.has({}, "")], [true, false, true, false], "has");

// ── The rows ──
eq(R.rows(N, "2026.12.30", "").map(r => [r.type, r.title]), [["release", "Title 2026.12.30"], ["kind", "New"], ["change", "A 2026.12.30"], ["kind", "Fixed"], ["change", "B 2026.12.30"]], "a release, then its changes by kind");
eq(R.rows(N, "2026.12.30", "")[0].date, "30 December 2026", "the date in words");
const one = R.parse(file(rel("2026.12.30", { title: "Same", summary: "From rime-shell pull request #64.", changes: [change("Same", "new", "What it does")] })));
eq(R.rows(one, "2026.12.30", "").map(r => [r.type, r.title, r.summary]), [["release", "Same", "What it does"]], "one change that is the release itself is said once");
const filler = R.parse(file(rel("2026.12.30", { summary: "From rime-os pull requests #1, #2 and #3." })));
eq(R.rows(filler, "2026.12.30", "")[0].summary, "", "a list of pull requests is not a summary");
eq(R.rows({}, "2026.12.30", ""), [], "nothing known, nothing drawn");
eq(new Set(R.rows(N, "", "").map(r => Object.keys(r).sort().join())).size, 1, "every row has the same fields");

// ── Fetching ──
const index = JSON.stringify({ schema: 1, releases: [{ id: "2027.01.02" }, { id: "2026.12.31", maintenance: true }, { id: "2026.12.30" }, { id: "2026.12.29" }, { id: "x" }] });
eq(R.wanted(index, {}, "2027.01.02", "2026.12.29"), ["2027.01.02", "2026.12.30"], "asked for: the update and what is between");
eq(R.wanted(index, N, "2027.01.02", "2026.12.29"), ["2027.01.02"], "never what is here already");
eq(R.wanted(index, {}, "2027.01.03", "2026.12.29").includes("2027.01.03"), false, "nor one the site does not have yet");
eq([R.wanted("", {}, "2027.01.02", ""), R.wanted("<html>", {}, "", "")], [[], []], "no index: nothing");
eq(R.ids(R.parseFetched(JSON.stringify(rel("2026.12.30")) + "\u001e<html>404\u001e" + JSON.stringify(rel("2026.12.29")) + "\u001e")), ["2026.12.30", "2026.12.29"], "answers, without the one that failed");

// ── Addresses ──
eq(R.parseUrl("https://rimeos.com/updates/2026.12.30?from=2026.12.29"), { id: "2026.12.30", from: "2026.12.29" }, "a release's page");
eq(R.parseUrl("https://rimeos.com/updates"), { id: "", from: "" }, "the list");
eq(R.parseUrl("https://rimeos.com/updates/2026.12.30?from=apex-v1.2.3"), { id: "2026.12.30", from: "" }, "from before releases had dates");
for (const bad of ["", null, "https://evil.example/updates/2026.12.30", "https://rimeos.com.evil.example/updates", "https://rimeos.com/updates/2026.12.30?from=x;rm", "file:///etc/passwd"]) eq(R.parseUrl(bad), null, "refused: " + bad);

console.log("releasenotes: passed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
