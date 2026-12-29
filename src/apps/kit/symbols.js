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
    bell: '<path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 1.5H5ZM10.5 20.5h3"/>',
    heart: '<path d="M12 19C8 16.2 5 13.5 5 10a3.7 3.7 0 0 1 7-1.7A3.7 3.7 0 0 1 19 10c0 3.5-3 6.2-7 9Z"/>',
    laptop: '<rect x="5" y="5.5" width="14" height="9.5" rx="2"/><path d="M3 18.5h18"/>',
    compass: '<circle cx="12" cy="12" r="8.5"/><path d="m15.5 8.5-2 5-5 2 2-5Z"/>',
    flip: '<path d="M19.6 10.2A8 8 0 0 0 5.6 7.4L4 9.2M4.4 13.8a8 8 0 0 0 14 2.8l1.6-1.8"/><path d="M4 5v4.2h4.2M20 19v-4.2h-4.2"/>',
    timer: '<circle cx="12" cy="13.5" r="7"/><path d="M12 10v3.5l2.3 1.6M10 3.5h4M12 3.5v3"/>',
    sliders: '<path d="M4 8h8.5M17.5 8H20M4 16h2.5M11.5 16H20"/><circle cx="15" cy="8" r="2.4"/><circle cx="9" cy="16" r="2.4"/>',
    looks: '<circle cx="12" cy="8.8" r="4.8"/><circle cx="8.4" cy="15" r="4.8"/><circle cx="15.6" cy="15" r="4.8"/>',
    heart: '<path d="M12 19.5S4 14.9 4 9.3A4.3 4.3 0 0 1 12 7a4.3 4.3 0 0 1 8 2.3c0 5.6-8 10.2-8 10.2Z"/>',
    hearted: '<path d="M12 19.5S4 14.9 4 9.3A4.3 4.3 0 0 1 12 7a4.3 4.3 0 0 1 8 2.3c0 5.6-8 10.2-8 10.2Z" fill="currentColor"/>',
    lock: '<rect x="5.5" y="11" width="13" height="8.8" rx="2.4"/><path d="M8.5 11V8.2a3.5 3.5 0 0 1 7 0V11"/>',
    mic: '<rect x="9" y="3.5" width="6" height="10.5" rx="3"/><path d="M5.8 11.5a6.2 6.2 0 0 0 12.4 0M12 17.7v2.8"/>',
    ears: '<path d="M7 4.5a3.3 3.3 0 0 1 2 6v8a1.6 1.6 0 0 1-3.2 0V11a3.3 3.3 0 0 1 1.2-6.5ZM17 4.5a3.3 3.3 0 0 0-2 6v8a1.6 1.6 0 0 0 3.2 0V11A3.3 3.3 0 0 0 17 4.5Z"/>',
    play: '<path d="M8.2 5.6v12.8a.6.6 0 0 0 .9.5l10-6.4a.6.6 0 0 0 0-1l-10-6.4a.6.6 0 0 0-.9.5Z" fill="currentColor"/>',
    bin: '<path d="M4.8 7h14.4M9.5 7V5.2a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1V7M6.6 7l.8 11.4a1.6 1.6 0 0 0 1.6 1.4h6a1.6 1.6 0 0 0 1.6-1.4L17.4 7M10.3 10.8v5M13.7 10.8v5"/>',
    sun: '<circle cx="12" cy="12" r="3.8"/><path d="M12 3.5v1.7M12 18.8v1.7M3.5 12h1.7M18.8 12h1.7M6 6l1.2 1.2M16.8 16.8 18 18M18 6l-1.2 1.2M7.2 16.8 6 18"/>',
    picture: '<rect x="4" y="5" width="16" height="14" rx="3"/><path d="m4.5 16 4.3-4.2 3.6 3.4 2.4-2.2 4.7 4.2"/><path d="M15.5 9.2h.01" stroke-width="3"/>',
    share: '<path d="M12 14.5V4M7.8 8 12 3.8 16.2 8M6.5 11.5H6A1.8 1.8 0 0 0 4.2 13.3v5.2A1.8 1.8 0 0 0 6 20.3h12a1.8 1.8 0 0 0 1.8-1.8v-5.2a1.8 1.8 0 0 0-1.8-1.8h-.5"/>',
    about: '<circle cx="12" cy="12" r="8.5"/><path d="M12 11.3v4.9M12 7.9h.01"/>',
    mail: '<rect x="3.6" y="5.6" width="16.8" height="12.8" rx="2.6"/><path d="m4.4 7.4 6.4 5a2 2 0 0 0 2.4 0l6.4-5"/>',
    folder: '<path d="M3.8 17.7V6.8A1.8 1.8 0 0 1 5.6 5h3.7l2.2 2.6h6.9a1.8 1.8 0 0 1 1.8 1.8v8.3a1.8 1.8 0 0 1-1.8 1.8H5.6a1.8 1.8 0 0 1-1.8-1.8Z"/>',
    cloud: '<path d="M7.3 18.5a4.3 4.3 0 0 1-.5-8.6 5.6 5.6 0 0 1 10.8 1.2 3.7 3.7 0 0 1-.5 7.4Z"/>'
}

function has(name) { return PATHS[name] !== undefined }
// `color` as "#rrggbb"
function source(name, color, weight) {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="' + color + '" stroke-width="' + weight + '" stroke-linecap="round" stroke-linejoin="round">' + PATHS[name].replace(/currentColor/g, color) + '</svg>'
    return "data:image/svg+xml," + encodeURIComponent(svg)
}
