.pragma library
// What the Camera app works out by itself. Node reads it too (tests/camera-app-logic-test.js).

const MODES = [
    { id: "long", name: "Long" },
    { id: "night", name: "Night" },
    { id: "photo", name: "Photo" },
    { id: "video", name: "Video" },
    { id: "pro", name: "Pro" }
]
const TIMERS = [0, 3, 10]
const FLASHES = ["off", "auto", "on"]
// Long side to short side. "Full" is a phone's whole screen, "Wide" what cinemas show.
const PHOTO_SHAPES = [{ value: "4:3", name: "4:3" }, { value: "3:2", name: "3:2" }, { value: "16:9", name: "16:9" }, { value: "20:9", name: "Full" }, { value: "5:4", name: "4:5" }, { value: "1:1", name: "1:1" }]
const FILM_SHAPES = [{ value: "16:9", name: "16:9" }, { value: "20:9", name: "Full" }, { value: "2.39:1", name: "Wide" }, { value: "5:4", name: "4:5" }, { value: "1:1", name: "1:1" }]
function ratio(shape) { const [a, b] = shape.split(":").map(Number); return a > 0 && b > 0 ? Math.min(Math.max(a, b) / Math.min(a, b), 2.4) : 4 / 3 }
const LAPSES = [1, 10, 30, 120]
const SECONDS = [1, 2, 4, 8, 15, 30, 60]

// Thirds of a stop, by the names photographers know them.
const SHUTTERS = [8000, 6400, 5000, 4000, 3200, 2500, 2000, 1600, 1250, 1000, 800, 640, 500, 400, 320, 250, 200, 160, 125, 100, 80, 60, 50, 40, 30, 25, 20, 15, 13, 10, 8, 6, 5, 4]
    .map(n => ({ value: 1e6 / n, name: "1/" + n, whole: [8000, 4000, 2000, 1000, 500, 250, 125, 60, 30, 15, 8, 4].includes(n) }))
const ISOS = [50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200]
    .map(n => ({ value: n, name: String(n), whole: [50, 100, 200, 400, 800, 1600, 3200].includes(n) }))
const KELVINS = _range(2000, 10000, 100).map(n => ({ value: n, name: n + " K", whole: n % 1000 === 0 }))
const DISTANCES = _range(0, 100, 2).map(n => ({ value: n / 100, name: n === 0 ? "Far" : n === 100 ? "Near" : String(n), whole: n % 20 === 0 }))
const EVS = _range(-12, 12, 1).map(n => ({ value: n / 3, name: ev(n / 3), whole: n % 3 === 0 }))
const STRENGTHS = _range(0, 100, 5).map(n => ({ value: n / 100, name: n + "%", whole: n % 25 === 0 }))
const SHIFTS = _range(-300, 300, 10).map(n => ({ value: n, name: n === 0 ? "None" : n + " ms", whole: n % 100 === 0 }))

// What is known about how late the chosen microphone is.
function matched(mics, id, lates) {
    const m = mics.find(m => id === "" ? m.normal : m.id === id)
    if (!m || !m.outside) return "Earbuds and other outside microphones are compared with the phone's own while you film"
    const late = lates[m.id]
    return late === undefined ? "Found out while you film, with the phone's own microphone" : late === 0 ? "On time in the last film" : Math.abs(late) + (late > 0 ? " ms late" : " ms early") + " in the last film, and put right"
}

function _range(from, to, by) { const out = []; for (let v = from; v <= to; v += by) out.push(v); return out }

function ev(v) { const r = Math.round(v * 10) / 10; return r === 0 ? "0" : (r > 0 ? "+" : "−") + Math.abs(r).toFixed(1).replace(/\.0$/, "") }
function shutter(us) { return us <= 0 ? "" : us >= 300000 ? (us / 1e6).toFixed(1) + " s" : nearest(SHUTTERS, us).name }
function kelvin(k) { return Math.round(k / 50) * 50 + " K" }

// The step nearest to a value; light goes by how many times more it is.
function index(steps, value) {
    const far = steps[0].value > 0 && steps[steps.length - 1].value > 0 ? s => Math.abs(Math.log(s.value / Math.max(value, 1e-9))) : s => Math.abs(s.value - value)
    let best = 0
    for (let i = 1; i < steps.length; i++) if (far(steps[i]) < far(steps[best])) best = i
    return best
}
function nearest(steps, value) { return steps[index(steps, value)] }

function next(list, now) { return list[(list.indexOf(now) + 1) % list.length] }
// The mode beside this one, or this one at the end of the row.
function beside(mode, by) { const i = MODES.findIndex(m => m.id === mode); return MODES[Math.max(0, Math.min(MODES.length - 1, i + by))].id }

function time(seconds) {
    const s = Math.floor(seconds), two = n => String(n).padStart(2, "0")
    return s >= 3600 ? Math.floor(s / 3600) + ":" + two(Math.floor(s / 60) % 60) + ":" + two(s % 60) : Math.floor(s / 60) + ":" + two(s % 60)
}
function zoom(z) { return z < 0.995 ? z.toFixed(1).replace(/^0/, "") : z.toFixed(1).replace(/\.0$/, "") }

// The rows of looks: those that are liked, Rime's own, and a row for each pack.
function packs(looks, liked) {
    const out = [""]
    for (const l of looks || []) if (l.pack && !out.includes(l.pack)) out.push(l.pack)
    return ((liked || []).some(id => (looks || []).some(l => l.id === id)) ? [LIKED] : []).concat(out)
}
const LIKED = "\u2665"
function packName(pack) { return pack === "" ? "Rime" : pack === LIKED ? "Liked" : pack }
// One of them. The picture as it is always comes first.
function row(looks, liked, pack) { return (looks || []).filter(l => l.id === "" || (pack === LIKED ? (liked || []).includes(l.id) : l.pack === pack)) }
function like(liked, id) { return liked.includes(id) ? liked.filter(l => l !== id) : liked.concat([id]) }
// What came of a file of looks, in words.
function added(what) {
    const n = what.added, packs = what.packs || []
    if (n === 0) return what.same > 1 ? "You have all of these already." : "You have this one already."
    const left = [what.bad > 0 ? what.bad + " couldn't be read." : "", what.presets > 0 ? what.presets + (what.presets === 1 ? " Lightroom preset was" : " Lightroom presets were") + " left out." : ""].filter(t => t)
    return [n === 1 ? "Added." : n + " looks added" + (packs.length === 1 ? ", under " + packs[0] : packs.length > 1 ? ", in " + packs.length + " packs" : "") + "."].concat(left).join(" ")
}

// The zooms that have a button: each camera at the back, and what the main one gives without making pixels up.
function stops(lenses) {
    const back = (lenses || []).filter(l => l.role !== "front").map(l => l.zoom)
    const out = back.slice()
    for (const z of [2, 5]) if (back.length > 0 && !back.some(b => Math.abs(b - z) < 0.3)) out.push(z)
    return out.sort((a, b) => a - b)
}
// Which of them the zoom is at: the last one it has reached.
function stop(list, z) { let at = 0; for (let i = 0; i < list.length; i++) if (z >= list[i] - 0.01) at = i; return at }

// 0 to 1 for a meter: 60 dB below full to full, as ears hear it.
function loud(v) { return v <= 0 ? 0 : Math.max(0, Math.min(1, 1 + 20 * Math.log10(v) / 60)) }

function hears(mic) {
    if (!mic) return ""
    return (mic.channels > 1 ? "Left and right" : "One microphone") + (mic.rate > 0 ? ", " + (mic.rate / 1000).toFixed(1).replace(/\.0$/, "") + " kHz" : "")
}
// "20260102_030405_2.jpg", said by a person. `now` is a Date.
function when(file, now) {
    const m = /^(\d{4})(\d\d)(\d\d)_(\d\d)(\d\d)/.exec(file)
    if (!m) return file.replace(/\.[^.]+$/, "")
    const day = new Date(+m[1], +m[2] - 1, +m[3]), today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
    const ago = Math.round((today - day) / 86400000)
    const months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    return (ago === 0 ? "Today" : ago === 1 ? "Yesterday" : +m[3] + " " + months[+m[2] - 1] + (+m[1] === now.getFullYear() ? "" : " " + m[1])) + ", " + +m[4] + ":" + m[5]
}
const PICTURES = ["*.jpg", "*.heic", "*.avif", "*.jxl", "*.mp4"]
// Qt shows these only by way of a JPEG.
function strange(file) { return /\.(heic|avif|jxl)$/i.test(file) }
function rawOf(file) { return file.replace(/\.(jpg|heic|avif|jxl)$/i, ".dng") }
const FORMATS = [
    { value: "jpg", name: "JPEG", about: "Opens everywhere, and bright lights shine on an HDR screen" },
    { value: "heic", name: "HEIC", about: "10 bit and smaller. Phones and Macs open it" },
    { value: "avif", name: "AVIF", about: "10 bit and small. Browsers open it" },
    { value: "jxl", name: "JPEG XL", about: "12 bit and small. Few apps open it yet" }
]
const RAWS = [
    { value: "", name: "No", about: "" },
    { value: "merged", name: "Merged", about: "A DNG of all the frames together, the cleanest. About 30 MB" },
    { value: "sensor", name: "One frame", about: "A DNG of one frame just as the sensor gave it. About 9 MB" }
]
function film(file) { return /\.mp4$/i.test(file) }
