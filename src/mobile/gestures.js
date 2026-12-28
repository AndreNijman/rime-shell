// ─── gestures.js ─────────────────────────────────────────────────────────────
// What a finger meant, once it is lifted. Plain functions, so node can ask the
// same questions the shell does (tests/mobile-logic-test.js).
//
// Distances are fractions of the screen, velocities are screens per second, and
// up and right are positive: a decision never depends on the panel's density.
// ─────────────────────────────────────────────────────────────────────────────

var FLICK = 0.55;        // faster than this is a flick, however short
var COMMIT = 0.12;       // a slow drag this far up has left the app
var HOME_AT = 0.42;      // and one this far up is going home
var SIDE = 0.18;         // a sideways drag this far changes app
var SIDE_FLICK = 0.9;

// The navigation pill, let go. view: where it began ("app", "home", "switcher").
// others: how many other apps are open. Returns "home", "switcher", "drawer",
// "previous" or "stay".
function navRelease(up, side, upSpeed, sideSpeed, view, others) {
    var sideways = Math.abs(side) > Math.abs(up);
    if (view === "app") {
        if (sideways) {
            // To the right only: the apps used before lie to the left. Turning
            // back before letting go cancels it.
            var far = side > SIDE && sideSpeed > -SIDE_FLICK;
            return (far || side > 0 && sideSpeed > SIDE_FLICK) && others > 0 ? "previous" : "stay";
        }
        if (upSpeed < -FLICK) return "stay";
        if (upSpeed > FLICK || up > HOME_AT) return "home";
        return up > COMMIT ? "switcher" : "stay";
    }
    if (sideways || upSpeed < 0) return "stay";
    var went = upSpeed > FLICK || up > COMMIT / 2;
    if (!went) return "stay";
    return view === "home" ? "drawer" : "home";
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
    module.exports = { navRelease: navRelease, panelRelease: panelRelease, lockoutSeconds: lockoutSeconds };
