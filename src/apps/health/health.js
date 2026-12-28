.pragma library
// Words, sums and shapes for the Health app. No Qt in here: tests/health-app-logic-test.js runs it in node.

const LANES = ["awake", "rem", "light", "deep"]
const NAMES = { awake: "Awake", rem: "REM", light: "Light", deep: "Deep", asleep: "Asleep" }

function length(ms) {
    const min = Math.round(ms / 60000), h = Math.floor(min / 60), m = min % 60
    return h && m ? h + " h " + m + " min" : h ? h + " h" : m + " min"
}
function grouped(n) { return String(Math.round(n)).replace(/\B(?=(\d{3})+$)/g, ",") }
// How many steps one block of the week's chart is, so that the best day takes no more than BLOCKS of them.
const BLOCKS = 6
function block(most) { return [2000, 3000, 4000, 5000, 10000, 20000].find(n => most <= n * BLOCKS) ?? Math.ceil(most / BLOCKS / 10000) * 10000 }
function distance(metres) { return metres >= 1000 ? (metres / 1000).toFixed(1) + " km" : Math.round(metres) + " m" }
function kind(k) { const s = k.replace(/_/g, " "); return s.charAt(0).toUpperCase() + s.slice(1) }
function empty(day) { return !day || Object.keys(day).every(k => k === "day") }
function last(list) { return list.reduce((a, b) => b[0] >= a[0] ? b : a) }

// A night: its parts as one, so waking for an hour at three does not make two of them; a nap stays its own.
function nights(sleep) {
    const out = []
    for (const s of (sleep || []).slice().sort((a, b) => a.start - b.start)) {
        const before = out[out.length - 1]
        if (before && s.start - before.end < 2 * 3600000) { before.end = Math.max(before.end, s.end); before.stages = before.stages.concat(s.stages) }
        else out.push({ start: s.start, end: s.end, stages: s.stages.slice() })
    }
    return out.map(n => {
        const time = {}
        for (const [from, to, stage] of n.stages) time[stage] = (time[stage] || 0) + to - from
        const awake = time.awake || 0
        const staged = LANES.slice(1).some(l => time[l])
        const slept = staged || time.asleep ? Object.keys(time).filter(k => k !== "awake").reduce((sum, k) => sum + time[k], 0) : n.end - n.start - awake
        return { start: n.start, end: n.end, time: time, slept: slept, stages: staged ? n.stages : [] }
    })
}

// Where each stage goes in a box one wide: its lane, and from where to where.
function bars(night) {
    const whole = night.end - night.start
    return night.stages.filter(s => LANES.includes(s[2])).map(([from, to, stage]) => ({
        lane: LANES.indexOf(stage), from: (from - night.start) / whole, to: (to - night.start) / whole }))
}

function oxygen(list) {
    const all = list.map(r => r[1])
    return { low: Math.round(Math.min(...all)), mean: Math.round(all.reduce((a, b) => a + b, 0) / all.length) }
}

// The lines behind a chart: round numbers, three or four of them, around what there is to show.
function scale(values, fromZero) {
    const low = fromZero ? 0 : Math.min(...values), high = Math.max(...values, fromZero ? 1 : low + 1)
    const rough = (high - low) / 3, ten = Math.pow(10, Math.floor(Math.log10(rough)))
    const step = Math.max(1, [1, 2, 5, 10].map(n => n * ten).find(n => n >= rough))
    const from = Math.floor(low / step) * step, to = Math.ceil(high / step) * step, ticks = []
    for (let at = from; at <= to; at += step) ticks.push(at)
    return { from: from, to: to, ticks: ticks }
}

// Readings as lines, broken where the watch was off for more than twenty minutes.
function runs(points) {
    const out = []
    points.forEach((p, i) => { if (i && p[0] - points[i - 1][0] <= 20) out[out.length - 1].push(p); else out.push([p]) })
    return out
}
function hours(list) { return list.map((n, i) => [i * 60, n]).filter(p => p[1] > 0) }

function ago(ms) {
    const min = Math.floor(ms / 60000)
    return min < 1 ? "just now" : min < 60 ? min + " min ago" : min < 1440 ? Math.floor(min / 60) + " h ago" : Math.floor(min / 1440) + (min < 2880 ? " day ago" : " days ago")
}
