.pragma library
// Rime's line drawings for the phone's own apps: a 24 unit square, lines 2
// wide with round ends. Drawn for Rime. `currentColor` where a part is filled.
const PATHS = {
    back: '<path d="m14.5 5.5-6.5 6.5 6.5 6.5"/>',
    next: '<path d="m9.5 6 6 6-6 6"/>',
    search: '<circle cx="10.8" cy="10.8" r="6.3"/><path d="m15.6 15.6 4.4 4.4"/>',
    x: '<path d="m6.5 6.5 11 11m0-11-11 11"/>',
    grid: '<path d="M6 6h.01M12 6h.01M18 6h.01M6 12h.01M12 12h.01M18 12h.01M6 18h.01M12 18h.01M18 18h.01" stroke-width="3.4"/>',
    compass: '<circle cx="12" cy="12" r="8.5"/><path d="m15.5 8.5-2 5-5 2 2-5Z"/>'
}

function has(name) { return PATHS[name] !== undefined }
// `color` as "#rrggbb"
function source(name, color, weight) {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="' + color + '" stroke-width="' + weight + '" stroke-linecap="round" stroke-linejoin="round">' + PATHS[name].replace(/currentColor/g, color) + '</svg>'
    return "data:image/svg+xml," + encodeURIComponent(svg)
}
