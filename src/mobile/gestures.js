// ─── gestures.js ─────────────────────────────────────────────────────────────
// What a finger meant, once it is lifted. Plain functions, so node can ask the
// same questions the shell does (tests/mobile-logic-test.js).
//
// Distances are fractions of the screen, velocities are screens per second, and
// up and right are positive: a decision never depends on the panel's density.
// ─────────────────────────────────────────────────────────────────────────────

var FLICK = 0.55;        // faster than this is a flick, however short
var MOVING = 0.05;       // slower than this, the finger has stopped
var LIFTED = 0.03;       // this far up, the app has left its place
var SIDE = 0.18;         // a sideways drag this far changes app
var SIDE_FLICK = 0.9;
var BACK_AT = 56;        // a swipe in from the side goes back from here, dp
var BACK_LEAST = 16;     // and a flick from here

// The navigation pill, let go. view: where it began ("app", "home", "switcher").
// older, newer: how many apps lie to each side (older is -1 with none open). paused: the finger stopped on
// its way up, and that was felt. Speed decides, not distance: still going up is
// home from any height. Returns "home", "switcher", "drawer", "older", "newer"
// or "stay".
function navRelease(up, side, upSpeed, sideSpeed, view, older, newer, paused) {
    var sideways = Math.abs(side) > Math.abs(up);
    if (view === "app") {
        if (sideways && !paused) {
            // Right is the app used before, left comes back. Turning round
            // before letting go cancels it.
            var way = side > 0 ? 1 : -1, far = side * way, speed = sideSpeed * way;
            var go = far > SIDE && speed > -SIDE_FLICK || speed > SIDE_FLICK;
            return !go ? "stay" : way > 0 ? (older > 0 ? "older" : "stay") : (newer > 0 ? "newer" : "stay");
        }
        if (upSpeed < -FLICK || up < LIFTED && upSpeed < FLICK) return "stay";
        if (upSpeed > (paused ? FLICK : MOVING)) return "home";
        return "switcher";
    }
    if (view === "home" && paused && upSpeed < FLICK && older >= 0) return "switcher";
    if (sideways || upSpeed < 0) return "stay";
    if (!(upSpeed > FLICK || up > 0.06)) return "stay";
    return view === "home" ? "drawer" : "home";
}

// A swipe in from a side edge, let go `inward` dp from where it began, moving
// at `speed` (widths per second, positive inward).
function backRelease(inward, speed) {
    if (speed < -SIDE_FLICK) return false;
    return inward >= BACK_AT || inward >= BACK_LEAST && speed > SIDE_FLICK;
}

// The key that means "back" to an app, then its modifiers. GTK 4, Qt and the
// browsers all take Alt+Left; Android apps (Waydroid) want the phone's own key.
// `listed` is what the apps' packages say (BackKeys.qml): a name itself before
// the longest beginning, "waydroid.*".
function backKey(appId, listed) {
    var id = appId || "", all = listed || {}, best = "";
    if (Object.prototype.hasOwnProperty.call(all, id)) return all[id];
    Object.keys(all).forEach(function (k) {
        if (k.slice(-1) === "*" && id.indexOf(k.slice(0, -1)) === 0 && k.length > best.length) best = k;
    });
    if (best !== "") return all[best];
    return /^waydroid/i.test(appId || "") ? ["XF86Back"] : ["Left", "alt"];
}

// { app: "Alt+Left" } as { app: ["Left", "alt"] }, without what is no key.
function readBackKeys(o) {
    var out = {};
    if (o === null || typeof o !== "object" || Array.isArray(o)) throw new Error("not a list of apps and keys");
    Object.keys(o).forEach(function (id) {
        var m = /^((?:(?:Ctrl|Alt|Shift|Super)\+)*)(Escape|BackSpace|Left|Right|Up|Down|Home|End|Prior|Next|Tab|Return|Delete|XF86Back|[a-z])$/.exec(o[id]);
        if (m) out[id] = [m[2]].concat(m[1].toLowerCase().split("+").filter(function (x) { return x; }));
    });
    return out;
}

// A panel that follows the finger (the shade, the app drawer), let go at
// `at` (0 closed, 1 open) moving at `speed` (positive opens). True: open.
function panelRelease(at, speed, wasOpen) {
    if (Math.abs(speed) > FLICK) return speed > 0;
    return wasOpen ? at > 0.7 : at > 0.3;
}

// ── Controls grow out of the camera ─────────────────────────────────────────
// All in units of a 411th of the screen's shorter side; `tall` is the screen's height.
var CAMERA = { wide: 118, deep: 34 };       // the notch before anything grows out of it
var SHADE_PULL = 380;                       // how far a finger pulls it open

// How far down it is at p (0 closed, 1 open): a little ahead of the finger that
// pulls it at first, and past it to the bottom edge by the end.
function shadeDepth(p, tall) { return CAMERA.deep + (SHADE_PULL - CAMERA.deep) * p + (tall - SHADE_PULL) * p * p * p; }
function shadeSlope(p, tall) { return SHADE_PULL - CAMERA.deep + 3 * (tall - SHADE_PULL) * p * p; }

// The p that has its edge there: it is under the finger that pushes it back up.
function shadeAt(depth, tall) {
    var a = 0, b = 1;
    for (var i = 0; i < 24; i++) { var m = (a + b) / 2; if (shadeDepth(m, tall) < depth) a = m; else b = m; }
    return (a + b) / 2;
}

// It widens first and deepens after: all of `full` by the time p is 1 / quick.
function notchWidth(p, full, quick) {
    var left = 1 - Math.min(1, Math.max(0, p) * quick);
    return CAMERA.wide + (full - CAMERA.wide) * (1 - left * left);
}

// How long the lock screen refuses another try after `fails` wrong ones in a
// row, in seconds. A PIN is short; without this it can be guessed by hand.
function lockoutSeconds(fails) {
    if (fails < 5) return 0;
    return Math.min(3600, 30 * Math.pow(2, Math.floor((fails - 5) / 2)));
}

// The middle one of a few numbers: a wild one among them does not count.
function middle(list) {
    return list.slice().sort(function (a, b) { return a - b })[list.length >> 1];
}

if (typeof module !== "undefined")
    module.exports = { navRelease: navRelease, backRelease: backRelease, backKey: backKey, readBackKeys: readBackKeys, panelRelease: panelRelease, CAMERA: CAMERA, SHADE_PULL: SHADE_PULL, shadeDepth: shadeDepth, shadeSlope: shadeSlope, shadeAt: shadeAt, notchWidth: notchWidth, lockoutSeconds: lockoutSeconds, middle: middle };
