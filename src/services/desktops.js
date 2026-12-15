// ─── desktops.js ─────────────────────────────────────────────────────────────
// Config → Desktops, away from QML so node can test it (tests/desktops-test.js).
//
// The input is /etc/rime/catalogue.json, the catalogue the running system was
// built with: `features` (each with `group`, `in_system`, `switch`, `title`,
// `summary`, `offered`) and `floors` (published variant → {disk_gb,
// store_bytes}, rime-os nix/release/floors.nix).
//
// Any number of desktops can be installed together (rime-os
// docs/nixos/desktops.md D3), so the system an action selects is every feature
// this system carries, desktops included, plus the desktop being installed or
// minus the one being removed. Its name is "plain", then those features sorted
// and joined by "-", as the release names its variants
// (nix/release/variants.nix). A combination the catalogue has no floor for gets
// no figure, never a neighbour's.
"use strict";

// The ids to look for when a catalogue predates the `group` field.
var KNOWN_IDS = ["gnome", "kde", "cosmic"]

function isDesktop(id, f) {
    return !!f && (f.group === "desktop" || (f.group === undefined && KNOWN_IDS.indexOf(id) >= 0))
}

// [{id, title, summary, inSystem, switchPath}]: Rime's order first (GNOME,
// KDE Plasma, COSMIC), then any other by id.
function desktops(cat) {
    if (!cat || !cat.features)
        return []
    var rank = function (id) { var i = KNOWN_IDS.indexOf(id); return i < 0 ? 99 : i }
    var ids = Object.keys(cat.features).sort(function (a, b) {
        return rank(a) - rank(b) || (a < b ? -1 : a > b ? 1 : 0)
    })
    var out = []
    for (var i = 0; i < ids.length; i++) {
        var id = ids[i], f = cat.features[id]
        if (!isDesktop(id, f) || f.offered === false)
            continue
        out.push({ id: id, title: f.title || id, summary: f.summary || "",
                   inSystem: f.in_system === true, switchPath: f.switch || "" })
    }
    return out
}

// The variant name for a set of feature ids.
function variantName(features) {
    var names = features.slice().sort()
    return ["plain"].concat(names).join("-")
}

// The features this system carries (desktops included).
function inSystem(cat) {
    var fs = (cat && cat.features) || {}
    return Object.keys(fs).filter(function (k) { return fs[k] && fs[k].in_system === true })
}

// The variant `rime install <id>` ("install") or `rime remove <id>` ("remove")
// selects. Any other verb: the variant this system is.
function variantAfter(cat, verb, id) {
    var now = inSystem(cat)
    if (verb !== "install" && verb !== "remove")
        return variantName(now)
    var rest = now.filter(function (k) { return k !== id })
    return variantName(verb === "install" ? rest.concat([id]) : rest)
}

function floorOf(cat, variant) {
    return cat && cat.floors ? cat.floors[variant] || null : null
}

// "Needs a disk of at least N GB": the floor of the system installing `id`
// selects. Empty when the catalogue publishes no floor for that combination.
function floorText(cat, id) {
    var fl = floorOf(cat, variantAfter(cat, "install", id))
    return fl && fl.disk_gb ? "Needs a disk of at least " + fl.disk_gb + " GB" : ""
}

// What a desktop costs on disk: the difference between the floor store sizes of
// the system with it and the system without it, everything else as it is now.
// Not installed: "Adds about X GB on disk". Installed: "Takes about X GB on
// disk" (removing it does not return the space at once: the old system stays
// until Rime prunes it). Empty when either floor is missing. A sentence of its
// own: the page joins the row's sentences with ". ".
function sizeText(cat, id) {
    var installed = inSystem(cat).indexOf(id) >= 0
    var withIt = floorOf(cat, variantAfter(cat, "install", id))
    var without = floorOf(cat, variantAfter(cat, "remove", id))
    if (!withIt || !without || !withIt.store_bytes || !without.store_bytes)
        return ""
    var bytes = withIt.store_bytes - without.store_bytes
    if (bytes <= 0)
        return ""
    return (installed ? "Takes about " : "Adds about ") + (bytes / 1e9).toFixed(1) + " GB on disk"
}

if (typeof module !== "undefined" && module.exports)
    module.exports = { KNOWN_IDS: KNOWN_IDS, isDesktop: isDesktop, desktops: desktops, variantName: variantName,
                       inSystem: inSystem, variantAfter: variantAfter, floorText: floorText, sizeText: sizeText }
