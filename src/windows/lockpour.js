.pragma library

// The lock's pour, as numbers: where the shade, the clock and the card are at
// time t (0 = the notch, 1 = the screen covered and the lock UI in place).
//
// Two surfaces draw it. The lock surface (Lockscreen.qml) runs t from 0 to 1
// as the lock arrives; the curtain over the desktop (UnlockCurtain.qml) runs it
// from 1 back to 0 after a correct password, once the session lock has already
// let go. Both read these functions, so the unlock retraces the arrival frame
// for frame (Andre: "make the unlock the exact same but in reverse").
//
// `m` is the Motion singleton (its curves and ease()); `still` is Reduce
// Motion or motion off, under which nothing travels and everything fades.

function clamp01(v) { return Math.max(0, Math.min(1, v)) }

// The shade's spread (width) and fall (height), 0 = the notch, 1 = the screen.
// Width leads: a band first, then down (and back up, then in).
function shadeW(m, still, t) {
    return still ? 1 : m.ease(m.emphasizedDecel, clamp01(t / 0.5))
}
function shadeH(m, still, t) {
    return still ? 1 : m.ease(m.emphasized, clamp01((t - 0.08) / 0.92))
}
// The notch colour it starts as, dissolving into the backdrop as it spreads.
function notchInk(m, still, w, h) {
    return still ? 0 : 1 - m.ease(m.standard, clamp01(Math.min(w, h * 4)))
}
// The clock and the card, once the shade is most of the way down.
function clock(m, still, t) {
    return still ? t : m.ease(m.emphasizedDecel, clamp01((t - 0.45) / 0.55))
}
function card(m, still, t) {
    return still ? t : m.ease(m.emphasizedDecel, clamp01((t - 0.55) / 0.45))
}
