// ─── words.js ────────────────────────────────────────────────────────────────
// What the keyboard offers for a word that is being typed. Plain functions,
// shared with tests/mobile-words-test.js. Nothing here leaves the phone.
//
// `dict` is words/en.txt as it is: a line a word, in the order of the words in
// small letters, each with how common it is as two hex digits (words/make.py).
// It is searched where it lies, so opening the keyboard costs reading a file.
//
// `mine` is { word: how often this person has typed it }.
// ─────────────────────────────────────────────────────────────────────────────

// Where a finger that meant one key lands on another.
var NEAR = { q: "wa", w: "qesa", e: "wrds", r: "etfd", t: "rygf", y: "tuhg", u: "yijh", i: "uokj", o: "iplk", p: "ol",
             a: "qwsz", s: "awedzx", d: "serfxc", f: "drtgcv", g: "ftyhvb", h: "gyujbn", j: "huiknm", k: "jiolm", l: "kop",
             z: "asx", x: "zsdc", c: "xdfv", v: "cfgb", b: "vghn", n: "bhjm", m: "njk" };
var LETTERS = "abcdefghijklmnopqrstuvwxyz'";
var OFFERED = 2;            // under it a word is known, and never offered
var MINE = 2;               // typed this often, a word the list lacks is a word
var KEEP = 1500;            // of a person's own

function wordAt(dict, start) { return dict.slice(start, dict.indexOf("\n", start) - 2); }
function lineStart(dict, i) { return i <= 0 ? 0 : dict.lastIndexOf("\n", i - 1) + 1; }

// Where the first word that is not before `low` starts.
function find(dict, low) {
    var lo = 0, hi = dict.length;           // both at the start of a line
    while (lo < hi) {
        var at = lineStart(dict, (lo + hi) >> 1);
        if (wordAt(dict, at).toLowerCase() < low) lo = dict.indexOf("\n", at) + 1;
        else hi = at;
    }
    return lo;
}
// Calls each(word, how common) for the words starting with `low`; exact: only the ones that are it.
function under(dict, low, exact, each) {
    for (var at = find(dict, low); at < dict.length;) {
        var end = dict.indexOf("\n", at), w = dict.slice(at, end - 2), l = w.toLowerCase();
        if (exact ? l !== low : l.lastIndexOf(low, 0) !== 0) break;
        each(w, parseInt(dict.slice(end - 2, end), 16));
        at = end + 1;
    }
}

// Everything one slip away from `low`, with what the slip costs.
function slips(low) {
    var out = {}, n = low.length, i, j;
    function add(w, cost) { if (w !== low && !(out[w] <= cost)) out[w] = cost; }
    for (i = 0; i < n; i++) {
        var a = low.slice(0, i), b = low.slice(i + 1), near = NEAR[low[i]] || "";
        add(a + b, low[i] === low[i - 1] ? 12 : 40);                                            // one too many
        if (i + 1 < n) add(a + low[i + 1] + low[i] + low.slice(i + 2), 15);                     // two swapped
        // The first letter is seldom the wrong one.
        for (j = 0; j < 26; j++) add(a + LETTERS[j] + b, (near.indexOf(LETTERS[j]) >= 0 ? 22 : 50) + (i === 0 ? 20 : 0));
    }
    for (i = 1; i <= n; i++)
        for (j = 0; j < LETTERS.length; j++)                                                    // one missing
            add(low.slice(0, i) + LETTERS[j] + low.slice(i), LETTERS[j] === "'" ? 5 : LETTERS[j] === low[i - 1] ? 12 : 32);
    return out;
}

// The word the way it was begun: "Hel" is Hello, "HEL" is HELLO.
function cased(w, typed) {
    if (typed.length > 1 && typed === typed.toUpperCase() && typed !== typed.toLowerCase()) return w.toUpperCase();
    if (typed[0] !== typed[0].toLowerCase()) return w[0].toUpperCase() + w.slice(1);
    return w;
}
// Qt's engine reads \p{L} and finds nothing with it.
function letter(c) { return c.toLowerCase() !== c.toUpperCase(); }
function isWord(s) {
    for (var i = 0; i < s.length; i++) if (!letter(s[i]) && "'’-".indexOf(s[i]) < 0) return false;
    return s.length > 0;
}
function plain(s) { return s.replace(/’/g, "'"); }

// Up to three, the best first.
function suggest(dict, mine, typed) {
    var said = plain(typed), low = said.toLowerCase(), best = {}, known = false;
    if (low.length > 30 || !isWord(low)) return [];
    function offer(w, score) {
        var c = cased(w, said);
        if (w.length > 1 && w === w.toUpperCase() && w.length !== low.length) score -= 45;       // initials are typed whole
        if (c !== said && !(best[c] >= score)) best[c] = score;
    }
    var used = Object.keys(mine), i;
    for (i = 0; i < used.length; i++) {
        var l = used[i].toLowerCase();
        if (l === low) known = known || mine[used[i]] >= MINE;
        if (mine[used[i]] >= MINE && l.lastIndexOf(low, 0) === 0) offer(used[i], 200 + Math.min(40, mine[used[i]] * 4) - (l === low ? 0 : l.length - low.length));
    }
    under(dict, low, false, function (w, f) {
        var same = w.length === low.length;
        if (same && f !== 1) known = true;
        // A longer word saves more but is less likely the one.
        if (f >= OFFERED) offer(w, same ? 260 + f : f - 2 * Math.min(6, w.length - low.length) - (/'s$/.test(w) ? 40 : 0));
    });
    // A word may be another one without its apostrophe: were, we're.
    if (known) for (i = 1; i <= low.length; i++)
        under(dict, low.slice(0, i) + "'" + low.slice(i), true, function (w, f) { if (f >= OFFERED) offer(w, f + 20); });
    if (!known && low.length > 1) {
        var near = slips(low), list = Object.keys(near);
        for (i = 0; i < list.length; i++)
            under(dict, list[i], true, function (w, f) { if (f >= OFFERED) offer(w, f + 25 - near[list[i]]); });
    }
    return Object.keys(best).sort(function (a, b) { return best[b] - best[a] || (a < b ? -1 : 1); }).slice(0, 3);
}

// What to remember of a word that was finished: the list's own way of writing
// it, a new word as it was typed, and nothing of what is not a word.
function toLearn(dict, word) {
    var w = plain(word).replace(/^['-]+|['-]+$/g, "");
    if (w.length < 2 || w.length > 30 || !isWord(w)) return "";
    var ways = [];
    under(dict, w.toLowerCase(), true, function (x, f) { ways.push({ w: x, f: f }); });
    if (ways.length === 0) return w;
    ways.sort(function (a, b) { return b.f - a.f; });
    return ways[0].f >= OFFERED ? ways[0].w : "";
}
function learn(dict, mine, word) {
    var w = toLearn(dict, word), out = {}, k;
    if (!w) return mine;
    for (k in mine) out[k] = mine[k];
    out[w] = Math.min(999, (out[w] || 0) + 1);
    var all = Object.keys(out);
    if (all.length > KEEP) {
        // The least used go, a fifth at once.
        all.filter(function (x) { return x !== w; }).sort(function (a, b) { return out[a] - out[b]; })
           .slice(0, KEEP / 5).forEach(function (x) { delete out[x]; });
    }
    return out;
}

// The next word, before a letter of it is typed: what most often follows the one
// before. "" is the start of a sentence.
var NEXT = {
    "": "I The Thanks", i: "am have don't", "i'm": "not going so", you: "can are have", we: "can are have", they: "are have were", he: "is was has",
    she: "is was has", it: "is was will", "it's": "a not the", that: "is was the", this: "is one week", there: "is are was", what: "is are do", how: "are do much",
    when: "you I we", where: "are is do", who: "is are was", why: "is do are", are: "you we they", is: "it the a", am: "not going so", was: "a the not", were: "you the not",
    have: "you a to", has: "been a to", had: "a to the", "don't": "know have want", do: "you we not", "didn't": "know have get", can: "you I we", "can't": "wait be do",
    could: "you be have", will: "be you have", "i'll": "be get have", would: "be you like", should: "be I we", to: "the be get", the: "same first other", a: "bit good lot",
    and: "the I then", or: "the a not", but: "I it the", so: "I much that", because: "I it of", if: "you I it", then: "I we the", of: "the it course", in: "the a my", on: "the my a",
    at: "the home work", for: "the a me", from: "the my a", with: "the you me", about: "the it that", by: "the a my", as: "well a soon", not: "sure a the", be: "a the there",
    been: "a there in", just: "a the got", good: "morning luck idea", see: "you the if", thank: "you", thanks: "for so again", please: "let send don't", let: "me us you",
    "let's": "go do see", me: "know to a", my: "phone name friend", your: "name phone day", our: "own new first", go: "to home back", going: "to on home", get: "the a it",
    got: "a the it", want: "to the a", need: "to a the", like: "to a that", love: "you it to", know: "what if how", think: "it I that", hope: "you it I", sorry: "I for about",
    yes: "I please it", no: "problem worries I", ok: "I cool thanks", okay: "I cool thanks", hey: "are can what", hi: "I how there", hello: "how I there", morning: "I how the",
    much: "better more for", very: "good much well", really: "good like want", too: "much many late", all: "the good of", one: "of more day", some: "of more time", more: "than of time",
    out: "of the for", up: "to the with", down: "the to there", back: "to in home", home: "now and from", now: "I and that", today: "I and at", tomorrow: "I at morning",
    tonight: "I at and", after: "the school that", before: "the I we", next: "week time to", last: "week night time", right: "now there after", still: "have be in", well: "I done as"
};
var ANY = "the and to";
function next(lead) {
    if (lead === "?") return [];
    return (Object.prototype.hasOwnProperty.call(NEXT, lead) ? NEXT[lead] : ANY).split(" ");
}

if (typeof module !== "undefined")
    module.exports = { find: find, slips: slips, suggest: suggest, toLearn: toLearn, learn: learn, cased: cased, next: next, KEEP: KEEP };
