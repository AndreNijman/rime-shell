.pragma library

// Picking a wallpaper with the keyboard, for both pickers.

// The ones whose file name holds what was typed.
function matching(walls, typed) {
    const q = String(typed || "").toLowerCase()
    return q === "" ? walls : walls.filter(p => p.split("/").pop().toLowerCase().indexOf(q) !== -1)
}
// The next (1) or previous (-1) one, round the ends; -1 when there is none.
function step(walls, preview, d) {
    if (!walls || walls.length === 0) return -1
    const i = walls.indexOf(preview)
    if (d < 0) return i <= 0 ? walls.length - 1 : i - 1
    return i < 0 || i >= walls.length - 1 ? 0 : i + 1
}
// What Enter applies: the previewed one if it is still listed, else the first.
function chosen(walls, preview) {
    if (!walls || walls.length === 0) return ""
    return walls.indexOf(preview) >= 0 ? preview : walls[0]
}
