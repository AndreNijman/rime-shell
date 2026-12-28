.pragma library
// Rime's line drawings for the phone's own apps: a 24 unit square, lines with
// round ends. Drawn for Rime.
const PATHS = {
    back: '<path d="m14.5 5.5-6.5 6.5 6.5 6.5"/>',
    next: '<path d="m9.5 6 6 6-6 6"/>',
    search: '<circle cx="10.8" cy="10.8" r="6.3"/><path d="m15.6 15.6 4.4 4.4"/>',
    plus: '<path d="M12 5.5v13M5.5 12h13"/>',
    check: '<path d="m5.5 12.5 4.3 4.3 8.7-9.6"/>',
    up: '<path d="M12 19V5.5M6 11.3l6-5.8 6 5.8"/>',
    enter: '<path d="M18.5 6v5.5a3 3 0 0 1-3 3H6M10 10.2l-4.3 4.3L10 18.8"/>',
    more: '<path d="M12 5.5h.01M12 12h.01M12 18.5h.01" stroke-width="3.4"/>',
    keyboard: '<rect x="3.2" y="6.5" width="17.6" height="11" rx="2"/><path d="M7 10h.01M10.3 10h.01M13.7 10h.01M17 10h.01M8.5 14h7"/>',
    copy: '<rect x="9" y="9" width="10.5" height="10.5" rx="2"/><path d="M15 5.8v-.3a1.5 1.5 0 0 0-1.5-1.5H6A1.5 1.5 0 0 0 4.5 5.5V13A1.5 1.5 0 0 0 6 14.5h.3"/>',
    paste: '<path d="M8.5 5.5H7a1.8 1.8 0 0 0-1.8 1.8v11.4A1.8 1.8 0 0 0 7 20.5h10a1.8 1.8 0 0 0 1.8-1.8V7.3A1.8 1.8 0 0 0 17 5.5h-1.5"/><rect x="8.5" y="3.5" width="7" height="4" rx="1.2"/>',
    x: '<path d="m6.5 6.5 11 11m0-11-11 11"/>',
    grid: '<path d="M6 6h.01M12 6h.01M18 6h.01M6 12h.01M12 12h.01M18 12h.01M6 18h.01M12 18h.01M18 18h.01" stroke-width="3.4"/>',
    calendars: '<rect x="4" y="5.2" width="16" height="15" rx="3"/><path d="M4 10.2h16M8.3 3.2v3.6M15.7 3.2v3.6"/>',
    compass: '<circle cx="12" cy="12" r="8.5"/><path d="m15.5 8.5-2 5-5 2 2-5Z"/>',
    bell: '<path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 1.5H5ZM10.5 20.5h3"/>',
    timer: '<circle cx="12" cy="13.5" r="7"/><path d="M12 10v3.5l2 1.5M9.5 3.5h5"/>',
    play: '<path d="M8 5.5v13l10.5-6.5Z" fill="currentColor"/>',
    heart: '<path d="M12 19C8 16.2 5 13.5 5 10a3.7 3.7 0 0 1 7-1.7A3.7 3.7 0 0 1 19 10c0 3.5-3 6.2-7 9Z"/>',
    laptop: '<rect x="5" y="5.5" width="14" height="9.5" rx="2"/><path d="M3 18.5h18"/>'
}

function has(name) { return PATHS[name] !== undefined }
// `color` as "#rrggbb"
function source(name, color, weight) {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="' + color + '" stroke-width="' + weight + '" stroke-linecap="round" stroke-linejoin="round">' + PATHS[name].replace(/currentColor/g, color) + '</svg>'
    return "data:image/svg+xml," + encodeURIComponent(svg)
}
