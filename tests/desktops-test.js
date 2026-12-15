#!/usr/bin/env node
// Config → Desktops (src/services/desktops.js): which desktops the page lists,
// and the system an install or a removal selects now that any number of
// desktops can be installed together (rime-os docs/nixos/desktops.md D3).
//     node tests/desktops-test.js
"use strict";
const path = require("path");
const D = require(path.join(process.env.RIME_SHELL_SRC || path.join(__dirname, "..", "src"), "services", "desktops.js"));
let passed = 0, failed = 0;
function is(n, got, want) {
    const ok = JSON.stringify(got) === JSON.stringify(want);
    if (ok) { passed++; console.log("  PASS  " + n) } else { failed++; console.log("  FAIL  " + n + "\n        got  " + JSON.stringify(got) + "\n        want " + JSON.stringify(want)) }
}

// The shape of /etc/rime/catalogue.json (rime-os nix/release/catalogue.nix),
// with floors as nix/release/floors.nix publishes them.
const GB = 1e9;
function catalogue(on) {
    const f = (group, title) => ({ group, title, summary: title + " summary", switch: "/var/lib/rime/switch/x" });
    const features = {
        cosmic: f("desktop", "COSMIC"), gaming: f(undefined, "Gaming"), gnome: f("desktop", "GNOME"),
        kde: f("desktop", "KDE Plasma"), virtualization: f(undefined, "Virtualization"),
    };
    for (const id of on) features[id].in_system = true;
    return {
        features,
        floors: {
            "plain": { disk_gb: 16, store_bytes: 10 * GB },
            "plain-gnome": { disk_gb: 18, store_bytes: 11.1 * GB },
            "plain-kde": { disk_gb: 19, store_bytes: 12.4 * GB },
            "plain-cosmic": { disk_gb: 19, store_bytes: 12.5 * GB },
            "plain-gnome-kde": { disk_gb: 20, store_bytes: 13.5 * GB },
            "plain-cosmic-gnome-kde": { disk_gb: 22, store_bytes: 15.8 * GB },
            "plain-gaming": { disk_gb: 19, store_bytes: 12 * GB },
            "plain-gaming-gnome": { disk_gb: 20, store_bytes: 13.1 * GB },
            // plain-gaming-gnome-kde deliberately missing: a combination with no floor.
        },
    };
}

// ── what the page lists ──
is("the desktops, in Rime's order, not the other features",
   D.desktops(catalogue([])).map(d => d.id), ["gnome", "kde", "cosmic"]);
is("an installed desktop is marked", D.desktops(catalogue(["gnome"])).map(d => d.inSystem), [true, false, false]);
const old = { features: { gnome: { title: "GNOME" }, gaming: { title: "Gaming" } } };
is("a catalogue from before `group` still finds the known ids", D.desktops(old).map(d => d.id), ["gnome"]);
const hidden = catalogue([]); hidden.features.cosmic.offered = false;
is("a desktop the release does not offer is left out", D.desktops(hidden).map(d => d.id), ["gnome", "kde"]);
is("no catalogue lists nothing", D.desktops(null), []);

// ── the system an action selects ──
is("this system's variant", D.variantAfter(catalogue(["gnome"]), "", ""), "plain-gnome");
is("installing KDE beside GNOME selects both", D.variantAfter(catalogue(["gnome"]), "install", "kde"), "plain-gnome-kde");
is("installing a third keeps the two", D.variantAfter(catalogue(["gnome", "kde"]), "install", "cosmic"),
   "plain-cosmic-gnome-kde");
is("other features stay in the name", D.variantAfter(catalogue(["gaming", "gnome"]), "install", "kde"),
   "plain-gaming-gnome-kde");
is("removing one keeps the other", D.variantAfter(catalogue(["gnome", "kde"]), "remove", "gnome"), "plain-kde");
is("removing the only one selects the base", D.variantAfter(catalogue(["kde"]), "remove", "kde"), "plain");
is("installing one already there names this system", D.variantAfter(catalogue(["gnome"]), "install", "gnome"),
   "plain-gnome");

// ── floors and sizes follow from that ──
is("KDE beside GNOME needs the two-desktop floor", D.floorText(catalogue(["gnome"]), "kde"),
   "Needs a disk of at least 20 GB");
is("KDE beside GNOME adds what the pair costs over GNOME alone", D.sizeText(catalogue(["gnome"]), "kde"),
   "Adds about 2.4 GB on disk");
is("COSMIC beside both", D.sizeText(catalogue(["gnome", "kde"]), "cosmic"), "Adds about 2.3 GB on disk");
is("an installed desktop says what it takes beside the others", D.sizeText(catalogue(["gnome", "kde"]), "gnome"),
   "Takes about 1.1 GB on disk");
is("one desktop on a plain system", D.sizeText(catalogue([]), "gnome"), "Adds about 1.1 GB on disk");
is("a combination with no published floor shows no floor", D.floorText(catalogue(["gaming", "gnome"]), "kde"), "");
is("... and no size", D.sizeText(catalogue(["gaming", "gnome"]), "kde"), "");
is("no floors at all shows nothing", D.sizeText({ features: catalogue([]).features }, "gnome"), "");

// ── what the row says after Install or Remove: what `rime` reported ──
// Outputs as the CLI prints them (stdout, then stderr), the current wording and the older one.
const removeStaged = [
    "rime: installing the plain-gnome system (switched on for this machine: gnome)",
    "rime: needs a restart: accounts-daemon.service would restart",
    "rime: your files, and the settings this desktop kept in your home folder, are kept",
    "rime: KDE Plasma is removed at the next restart; until then it stays at the login screen.",
].join("\n");
is("a removal staged for the restart", D.outcome(removeStaged, 0),
   { status: "Removes at the next restart",
     line: "KDE Plasma is removed at the next restart; until then it stays at the login screen.", failed: false });
const removeOld = [
    "rime: 2026.12.15.10 → 2026.12.15.10",
    "rime: this update installs for the next restart.",
    "rime: KDE Plasma is removed from the next restart.",
    "rime: your files, and the settings this desktop kept in your home folder, are kept",
].join("\n");
is("... from an older CLI, whose last line is not the outcome", D.outcome(removeOld, 0),
   { status: "Removes at the next restart", line: "KDE Plasma is removed from the next restart.", failed: false });
is("a removal that went live", D.outcome("rime: GNOME is removed.\nrime: your files ... are kept", 0).status, "Removed");
is("an install staged for the restart",
   D.outcome("rime: alex's GNOME session is open, so the running system is not switched for KDE Plasma\n"
             + "rime: KDE Plasma is installed for the next restart. Restart, then choose KDE Plasma at the login screen.", 0).status,
   "Installs at the next restart");
is("an install that went live", D.outcome("rime: KDE Plasma is installed. Log out and choose KDE Plasma at the login screen.", 0),
   { status: "Installed", line: "KDE Plasma is installed. Log out and choose KDE Plasma at the login screen.", failed: false });
is("an install the release has no system for",
   D.outcome("rime: KDE Plasma is not installed: this release has no system with it and the other features", 0).status,
   "Not installed");
is("a newer release waiting for the restart decides it (a refusal, not a failure)",
   D.outcome("rime: gnome: release 2026.12.16 is installed for the next restart, and its `rime` decides this, not the one "
             + "running now. Restart, then run `sudo rime install gnome` again. Nothing was changed.", 1).status,
   "Restart first");
is("a machine behind its newest release changes no desktop (a refusal with a way forward, not a failure)",
   D.outcome("rime: error: gnome: this machine is running 2026.12.14.3, older than the newest release it has installed "
             + "(2026.12.15.10). Desktops can only be added or removed on the newest installed release: restart into "
             + "2026.12.15.10, or run `sudo rime update` (and restart if it asks), then run `sudo rime install gnome` "
             + "again. Nothing was changed.", 1),
   { status: "Needs the newest release",
     line: "error: gnome: this machine is running 2026.12.14.3, older than the newest release it has installed "
           + "(2026.12.15.10). Desktops can only be added or removed on the newest installed release: restart into "
           + "2026.12.15.10, or run `sudo rime update` (and restart if it asks), then run `sudo rime install gnome` "
           + "again. Nothing was changed.", failed: false });
is("a failure shows the CLI's last line", D.outcome("rime: kde: no space left", 1),
   { status: "Failed", line: "kde: no space left", failed: true });
is("pkexec dismissed", D.outcome("", 126), { status: "", line: "Not authorized.", failed: true });
is("a failure does not read an earlier line as the outcome",
   D.outcome("rime: KDE Plasma is installed.\nrime: then it broke", 1).status, "Failed");

is("a line no rule knows (a newer CLI's wording) is neutral, never 'Installed'",
   D.outcome("rime: your files ... are kept\nrime: GNOME goes away when you next start the computer.", 0),
   { status: "Restart to finish", line: "GNOME goes away when you next start the computer.", failed: false });
is("... and so is no output at all", D.outcome("", 0), { status: "Restart to finish", line: "Done.", failed: false });

// Every line the current `rime` ends a desktop install or removal with, as it prints it, with its exit status and
// the status this page shows for it. The file is rime-os rimed/rime/tests/fixtures/desktop-outcomes.tsv, byte for
// byte; rime-os checks it against what its code prints (every_desktop_outcome_line_is_the_one_settings_parses).
const fs = require("fs");
const tsv = fs.readFileSync(path.join(__dirname, "fixtures", "desktops", "outcomes.tsv"), "utf8").split("\n").filter(Boolean);
is("the outcome list from rime-os is all there", tsv.length >= 11, true);
for (const rec of tsv) {
    const [status, code, line] = rec.split("\t");
    is("rime prints (exit " + code + "): " + line.slice(0, 70), D.outcome(line, Number(code)).status, status);
}

console.log("\npassed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
