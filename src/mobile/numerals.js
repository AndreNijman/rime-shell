// The big clock's numerals: one even stroke at any height, so that a tall one is
// not a thin one stretched. Centre lines, as SVG paths, in a box of w by h with
// a stroke of s; what leaves the box is cut off there (the foot of a 7).

var WIDE = { "1": 0.62, ":": 0.34 };

function digit(n, ox, w, h, s) {
    var a = s / 2, x0 = ox + a, x1 = ox + w - a, y0 = a, y1 = h - a, r = (x1 - x0) / 2, cx = ox + w / 2, m = h * 0.47, end = s * 0.15;
    function p(x, y) { return x.toFixed(2) + " " + y.toFixed(2); }
    function M(x, y) { return "M" + p(x, y); }
    function L(x, y) { return "L" + p(x, y); }
    function A(x, y, back) { return "A" + r.toFixed(2) + " " + r.toFixed(2) + " 0 0 " + (back ? 0 : 1) + " " + p(x, y); }
    switch (n) {
    case "0": return M(x0, y0 + r) + A(x1, y0 + r) + L(x1, y1 - r) + A(x0, y1 - r) + "Z";
    case "2": return M(x0, y0 + r + end) + L(x0, y0 + r) + A(x1, y0 + r) + L(x1, h * 0.3)
                   + "C" + p(x1, h * 0.58) + " " + p(x0, h * 0.6) + " " + p(x0, y1) + L(ox + w, y1);
    case "3": return M(x0, y0 + r + end) + L(x0, y0 + r) + A(x1, y0 + r) + L(x1, m - r) + A(cx, m) + L(cx - r * 0.25, m)
                   + M(cx, m) + A(x1, m + r) + L(x1, y1 - r) + A(x0, y1 - r) + L(x0, y1 - r - end);
    case "4": return M(x0 + r * 0.95 + s * 0.12, -s) + L(x0, h * 0.7) + L(ox + w, h * 0.7) + M(x1 - r * 0.42, h * 0.42) + L(x1 - r * 0.42, h);
    case "5": return M(x1, y0) + L(x0, y0) + L(x0, h * 0.4 + r) + A(x1, h * 0.4 + r) + L(x1, y1 - r) + A(x0, y1 - r) + L(x0, y1 - r - end);
    case "6": return M(x1, y0 + r + end) + L(x1, y0 + r) + A(x0, y0 + r, true) + L(x0, y1 - r) + A(x1, y1 - r, true)
                   + L(x1, h * 0.4 + r) + A(x0, h * 0.4 + r, true);
    case "7": return M(ox, y0) + L(x1, y0) + L(x0 + r * 0.5, h + s);
    case "8": return M(x0, y0 + r) + A(x1, y0 + r) + L(x1, m - r) + A(x0, m - r) + "Z"
                   + M(x0, m + r) + A(x1, m + r) + L(x1, y1 - r) + A(x0, y1 - r) + "Z";
    case "9": return M(x0, y1 - r - end) + L(x0, y1 - r) + A(x1, y1 - r, true) + L(x1, y0 + r) + A(x0, y0 + r, true)
                   + L(x0, h * 0.6 - r) + A(x1, h * 0.6 - r, true);
    }
    return "";
}

// The 1 is an outline: a stroke's slanted end is drawn without smoothing.
function one(ox, w, h, s) {
    var a = s / 2, x0 = ox + a * 0.8, x1 = ox + w - a, y0 = a + w * 0.42, y1 = a * 1.3;
    var far = Math.hypot(x1 - x0, y1 - y0), dx = (x1 - x0) / far, dy = (y1 - y0) / far;     // along its flag
    var nx = dy * a, ny = -dx * a;                                                          // and half a stroke above it
    function p(x, y) { return x.toFixed(2) + " " + y.toFixed(2); }
    return "M" + p(x0 + nx, y0 + ny) + "L" + p(x1 + nx, y1 + ny)
         + "A" + a.toFixed(2) + " " + a.toFixed(2) + " 0 0 1 " + p(x1 + a, y1) + "L" + p(x1 + a, h) + "L" + p(x1 - a, h)
         + "L" + p(x1 - a, y0 - ny + dy / dx * (x1 - a - x0 + nx)) + "L" + p(x0 - nx, y0 - ny) + "Z";
}

// { width, dots: [{ x, y }], hours: { lines, solids }, minutes: { lines, solids } }:
// what is before the colon and what is after it. A dot's radius is 0.58 of the stroke.
function set(text, w, h, s, gap) {
    var x = 0, dots = [], hours = { lines: "", solids: "" }, minutes = { lines: "", solids: "" }, part = hours;
    for (var i = 0; i < text.length; i++) {
        var wide = w * (WIDE[text[i]] || 1);
        if (text[i] === ":") { dots.push({ x: x + wide / 2, y: h * 0.36 }, { x: x + wide / 2, y: h * 0.64 }); part = minutes; }
        else if (text[i] === "1") part.solids += one(x, wide, h, s);
        else part.lines += digit(text[i], x, wide, h, s);
        x += wide + gap;
    }
    return { width: Math.max(0, x - gap), dots: dots, hours: hours, minutes: minutes };
}

if (typeof module !== "undefined") module.exports = { set: set };
