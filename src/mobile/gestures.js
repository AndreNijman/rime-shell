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
function backKey(appId) {
    return /^waydroid/i.test(appId || "") ? ["XF86Back"] : ["Left", "alt"];
}

// A panel that follows the finger (the shade, the app drawer), let go at
// `at` (0 closed, 1 open) moving at `speed` (positive opens). True: open.
function panelRelease(at, speed, wasOpen) {
    if (Math.abs(speed) > FLICK) return speed > 0;
    return wasOpen ? at > 0.7 : at > 0.3;
}

// How long the lock screen refuses another try after `fails` wrong ones in a
// row, in seconds. A PIN is short; without this it can be guessed by hand.
function lockoutSeconds(fails) {
    if (fails < 5) return 0;
    return Math.min(3600, 30 * Math.pow(2, Math.floor((fails - 5) / 2)));
}

if (typeof module !== "undefined")
    module.exports = { navRelease: navRelease, backRelease: backRelease, backKey: backKey, panelRelease: panelRelease, lockoutSeconds: lockoutSeconds };
