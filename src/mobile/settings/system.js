// ─── system.js ───────────────────────────────────────────────────────────────
// What nmcli, mmcli and rime-hwcheck.py said, as the settings show it. Plain
// functions (tests/mobile-settings-test.js). Nothing here guesses: an answer
// that could not be read is its own case, never "none".
// ─────────────────────────────────────────────────────────────────────────────

// nmcli -t escapes ":" and "\" inside a value with a backslash.
function fields(line) {
    var out = [""], i = 0;
    for (; i < line.length; i++) {
        var c = line[i];
        if (c === "\\" && i + 1 < line.length) out[out.length - 1] += line[++i];
        else if (c === ":") out.push("");
        else out[out.length - 1] += c;
    }
    return out;
}

// `nmcli -t -f UUID,TYPE,ACTIVE,NAME connection show`
function vpns(text) {
    return String(text).split("\n").map(fields)
        .filter(function (f) { return f.length === 4 && (f[1] === "vpn" || f[1] === "wireguard"); })
        .map(function (f) { return { uuid: f[0], active: f[2] === "yes", name: f[3] }; });
}

// `mmcli -m any -J`. { found, line, detail }
function modem(text, code) {
    if (code === 127) return { found: false, line: "Not available", detail: "ModemManager is not installed" };
    var m = null;
    try { m = JSON.parse(text).modem.generic; } catch (e) {}
    if (!m) return { found: false, line: "No modem found", detail: "Calls, texts and mobile data need the modem driver" };
    var g3 = {};
    try { g3 = JSON.parse(text).modem["3gpp"] || {}; } catch (e) {}
    var said = function (v) { return typeof v === "string" && v !== "" && v !== "--" ? v : ""; };
    var state = said(m.state), carrier = said(g3["operator-name"]);
    var tech = (m["access-technologies"] || []).map(said).filter(function (t) { return t !== ""; }).join(", ").toUpperCase();
    var signal = m["signal-quality"] ? said(m["signal-quality"].value) : "";
    if (state === "failed")
        return { found: true, line: said(m["state-failed-reason"]) === "sim-missing" ? "No SIM" : "The modem failed", detail: said(m["state-failed-reason"]) };
    if (state === "locked") return { found: true, line: "SIM is locked", detail: "It needs its PIN" };
    if (state === "registered" || state === "connected" || state === "connecting")
        return { found: true, line: carrier || "On a network", detail: [tech, signal !== "" ? signal + "% signal" : ""].filter(function (s) { return s !== ""; }).join(", ") };
    return { found: true, line: state === "searching" ? "Looking for a network" : "Not connected", detail: "" };
}

// Of what DiskService lists, the one a person fills: where their files are, or
// else the root, or else the first.
function mainDisk(disks) {
    var at = function (m) { return disks.filter(function (d) { return d.mount === m; })[0]; };
    return at("/home") || at("/var/home") || at("/") || at("/var") || at("/nix") || disks[0] || null;
}
// "38 GB", "128 GB": what stands beside the 38.
function unit(used, total) {
    var u = String(used).split(" ")[1] || "";
    return (u !== "" && u !== String(total).split(" ")[1] ? u + " " : "") + "of " + total;
}

// What rime-hwcheck.py printed, with what the person said about each part.
// Only a person can say a part works: a driver that loaded proves a driver.
function parts(text, verdicts) {
    var list = null;
    try { list = JSON.parse(text).parts; } catch (e) {}
    if (!Array.isArray(list)) return null;
    return list.map(function (p) {
        var v = verdicts && verdicts[p.id] ? verdicts[p.id] : null;
        var said = v === null ? "" : v.works ? "You said it works" : "You said it does not work";
        var tone = p.state === "missing" ? "off" : v === null ? (p.state === "found" ? "found" : "unknown") : v.works ? "good" : "bad";
        return { id: p.id, label: p.label, glyph: p.glyph, state: p.state, detail: p.detail, test: p.test || "", tone: tone, said: p.state === "missing" ? "" : said };
    });
}
function summary(list) {
    var good = 0, bad = 0, found = 0, missing = 0, unknown = 0;
    list.forEach(function (p) {
        if (p.tone === "good") good++; else if (p.tone === "bad") bad++;
        else if (p.tone === "found") found++; else if (p.tone === "off") missing++; else unknown++;
    });
    var out = [good + " of " + list.length + " confirmed working"];
    if (found > 0) out.push(found + " found, not tested");
    if (bad > 0) out.push(bad + " not working");
    if (missing > 0) out.push(missing + " with no driver");
    if (unknown > 0) out.push(unknown + " not known");
    return out.join(", ");
}

// passwd's own words, for a person. "" when it worked.
function passwdProblem(code, text) {
    if (code === 0) return "";
    var t = String(text).toLowerCase();
    if (code === 127) return "This system has no way to change it here";
    if (/authentication (token manipulation|failure)|current .*(not match|incorrect)|password unchanged.*incorrect/.test(t) && !/bad password|must choose|too (short|simple|similar)/.test(t))
        return "Your current PIN or password was not right";
    if (/too short|longer password/.test(t)) return "The system wants a longer one";
    if (/bad password|too simple|too similar|dictionary|palindrome/.test(t)) return "The system refused it as too easy to guess";
    return "It was not changed (passwd ended with " + code + ")";
}

// One app's line under App access. a: PermissionsService's own, whose words are
// the desktop's; name: the app's, "" where it is not a known one.
function access(a, name) {
    if (a.native) return { name: "Apps that came with the system", detail: "They can use everything on this phone, and that can’t be turned off here" };
    return { name: name || a.id,
             detail: a.controllable > 0 ? a.controllable + (a.controllable === 1 ? " permission" : " permissions") + " you can turn off" : "Nothing you can turn off" };
}

if (typeof module !== "undefined")
    module.exports = { mainDisk: mainDisk, unit: unit, fields: fields, vpns: vpns, modem: modem, parts: parts, summary: summary, passwdProblem: passwdProblem, access: access };
