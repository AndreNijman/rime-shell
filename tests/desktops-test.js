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
   "adds about 2.4 GB on disk");
is("COSMIC beside both", D.sizeText(catalogue(["gnome", "kde"]), "cosmic"), "adds about 2.3 GB on disk");
is("an installed desktop says what it takes beside the others", D.sizeText(catalogue(["gnome", "kde"]), "gnome"),
   "takes about 1.1 GB on disk");
is("one desktop on a plain system", D.sizeText(catalogue([]), "gnome"), "adds about 1.1 GB on disk");
is("a combination with no published floor shows no floor", D.floorText(catalogue(["gaming", "gnome"]), "kde"), "");
is("... and no size", D.sizeText(catalogue(["gaming", "gnome"]), "kde"), "");
is("no floors at all shows nothing", D.sizeText({ features: catalogue([]).features }, "gnome"), "");

console.log("\npassed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
