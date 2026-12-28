.pragma library
// Rime's line drawings for the phone's own apps: a 24 unit square, lines 2
// wide with round ends. Drawn for Rime. `currentColor` where a part is filled.
const PATHS = {
    back: '<path d="m14.5 5.5-6.5 6.5 6.5 6.5"/>',
    next: '<path d="m9.5 6 6 6-6 6"/>',
    search: '<circle cx="10.8" cy="10.8" r="6.3"/><path d="m15.6 15.6 4.4 4.4"/>',
    x: '<path d="m6.5 6.5 11 11m0-11-11 11"/>',
    check: '<path d="m5.5 12.5 4.2 4.2L18.5 8"/>',
    grid: '<path d="M6 6h.01M12 6h.01M18 6h.01M6 12h.01M12 12h.01M18 12h.01M6 18h.01M12 18h.01M18 18h.01" stroke-width="3.4"/>',
    compass: '<circle cx="12" cy="12" r="8.5"/><path d="m15.5 8.5-2 5-5 2 2-5Z"/>',
    phone: '<rect x="7" y="3.5" width="10" height="17" rx="2.8"/><path d="M11 17.5h2"/>',
    chat: '<path d="M7 5h10a3 3 0 0 1 3 3v6a3 3 0 0 1-3 3h-5l-4 3v-3H7a3 3 0 0 1-3-3V8a3 3 0 0 1 3-3Z"/>',
    game: '<path d="M8 7.5h8a5 5 0 0 1 4.8 4l.7 3.5a2.4 2.4 0 0 1-4.3 1.9L15.5 15h-7l-1.7 1.9A2.4 2.4 0 0 1 2.5 15l.7-3.5a5 5 0 0 1 4.8-4ZM8.5 10v2.5M7.25 11.25h2.5M15.5 11.3h.01"/>',
    music: '<path d="M9.5 17V6l9-1.8V15"/><circle cx="7" cy="17" r="2.5"/><circle cx="16" cy="15" r="2.5"/>',
    picture: '<rect x="4" y="5" width="16" height="14" rx="3"/><path d="m4.5 16.5 4.5-4.5 3.5 3.5 2.5-2.5 4.5 4M14.5 9.2h.01"/>',
    news: '<path d="M4.5 6.5h11v11a2 2 0 0 0 2 2h-11a2 2 0 0 1-2-2ZM15.5 10h4v7.5a2 2 0 0 1-4 0M8 10h4M8 13.5h4"/>',
    learn: '<path d="m3 9.5 9-4.5 9 4.5-9 4.5ZM7 12v4.5c3 2.3 7 2.3 10 0V12"/>',
    globe: '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c4.5 5 4.5 12 0 17-4.5-5-4.5-12 0-17Z"/>',
    work: '<rect x="4" y="8" width="16" height="11" rx="2.5"/><path d="M9 8V5h6v3M4 13h16"/>',
    code: '<path d="m8 7-5 5 5 5M16 7l5 5-5 5"/>',
    tools: '<path d="M4.5 8h9M18 8h1.5M4.5 16H6M10.5 16h9"/><circle cx="15.7" cy="8" r="2.2"/><circle cx="8.3" cy="16" r="2.2"/>',
    folder: '<path d="M4 8a2 2 0 0 1 2-2h3.5l2 2.5H18a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2Z"/>',
    wifi: '<path d="M3.5 9.5a12.5 12.5 0 0 1 17 0M6.5 13a8 8 0 0 1 11 0"/><circle cx="12" cy="17.3" r="1.7" fill="currentColor" stroke="none"/>',
    mic: '<rect x="9" y="3.5" width="6" height="11" rx="3"/><path d="M5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v3"/>',
    camera: '<path d="M4 8.5A1.5 1.5 0 0 1 5.5 7H8l1.5-2h5L16 7h2.5A1.5 1.5 0 0 1 20 8.5v9a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 17.5Z"/><circle cx="12" cy="12.8" r="3.3"/>',
    unlocked: '<rect x="5.5" y="10.5" width="13" height="9.5" rx="2.5"/><path d="M8.5 10.5V8a3.5 3.5 0 0 1 6.8-1.2"/>',
    talk: '<path d="M4 9h13M13.5 5.5 17 9l-3.5 3.5M20 15H7M10.5 11.5 7 15l3.5 3.5"/>',
    info: '<circle cx="12" cy="12" r="8"/><path d="M12 11.5V16M12 8.2v.01"/>',
    warn: '<path d="M12 4.5 20.5 19h-17ZM12 10v4M12 16.5v.01"/>',
    box: '<path d="m12 3.5 7.5 4.2v8.6L12 20.5l-7.5-4.2V7.7ZM4.8 8 12 12l7.2-4M12 12v8"/>',
    android: '<path d="M4 17a8 8 0 0 1 16 0ZM7 6l2 3.5M17 6l-2 3.5M9 13.7h.01M15 13.7h.01"/>',
    shop: '<path d="M5.5 8h13l1 10.5a1.5 1.5 0 0 1-1.5 1.5H6a1.5 1.5 0 0 1-1.5-1.5ZM8.5 11V7a3.5 3.5 0 0 1 7 0v4"/>'
}

function has(name) { return PATHS[name] !== undefined }
// `color` as "#rrggbb"
function source(name, color, weight) {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="' + color + '" stroke-width="' + weight + '" stroke-linecap="round" stroke-linejoin="round">' + PATHS[name].replace(/currentColor/g, color) + '</svg>'
    return "data:image/svg+xml," + encodeURIComponent(svg)
}
