// ─── radio.js ────────────────────────────────────────────────────────────────
// What `rfkill -rno TYPE,SOFT list` says of airplane mode. Plain, for Node too.
// ─────────────────────────────────────────────────────────────────────────────
function airplane(text) {
    var rows = text.trim().split("\n").filter(function (l) { return l !== ""; }).map(function (l) { return l.trim().split(/\s+/); });
    var kinds = rows.map(function (r) { return r[0]; }).filter(function (k, i, all) { return all.indexOf(k) === i; });
    return kinds.length > 1 && rows.every(function (r) { return r[1] === "blocked"; });
}

if (typeof module !== "undefined") module.exports = { airplane: airplane };
