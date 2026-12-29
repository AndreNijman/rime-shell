#!/usr/bin/env node
// What the phone's keyboard offers and what it remembers (src/mobile/words.js),
// against the list it ships with.
"use strict";
const assert = require("assert"), fs = require("fs"), path = require("path");
const dir = path.join(__dirname, "../src/mobile");
const W = require(dir + "/words.js");
const dict = fs.readFileSync(dir + "/words/en.txt", "utf8");
let n = 0;
const eq = (got, want, what) => { assert.deepStrictEqual(got, want, what); n++; };
const best = (typed, mine) => W.suggest(dict, mine || {}, typed)[0];

// ── the list ─────────────────────────────────────────────────────────────────
const lines = dict.split("\n");
eq(lines.pop(), "", "it ends with a line's end");
eq(lines.filter(l => !/^\D+[0-9a-f]{2}$/.test(l)), [], "every line is a word and two digits");
const low = lines.map(l => l.slice(0, -2).toLowerCase());
eq(low.findIndex((w, i) => i > 0 && w < low[i - 1]), -1, "in the order it is searched in");
for (const i of [0, 1, 777, 30000, lines.length - 1])
    eq(dict.startsWith(lines[low.indexOf(low[i])], W.find(dict, low[i])), true, "finds " + low[i]);
eq(W.find(dict, "\uffff"), dict.length);
eq(fs.existsSync(dir + "/words/NOTICE"), true, "with the licence it came under");

// ── what it offers ───────────────────────────────────────────────────────────
eq(best("th"), "the");
eq(best("Th"), "The", "as it was begun");
eq(best("HOUS"), "HOUSE");
eq(best("teh"), "the", "two swapped");
eq(best("recieve"), "receive");
eq(best("tomorow"), "tomorrow", "one missing");
eq(best("gooing"), "going", "one too many");
eq(best("dont"), "don't");
eq(best("cant"), "can't", "a word, but seldom the one meant");
eq(best("i"), "I");
eq(best("perth"), "Perth");
eq(best("color"), "colour", "as it is written here");
eq(best("traveling"), "travelling");
eq(best("don’t") === "don't", false, "nothing to change");
eq(W.suggest(dict, {}, "wna").slice(0, 2).includes("WNBA"), false, "initials wait until they are typed");
eq(W.suggest(dict, {}, ""), []);
eq(W.suggest(dict, {}, "x9"), [], "not a word");
eq(W.suggest(dict, {}, "a".repeat(40)), []);
for (const w of "abcdefghijklmnopqrstuvwxyz") eq(W.suggest(dict, {}, w).length <= 3, true);
const rude = lines.filter(l => l.endsWith("00")).map(l => l.slice(0, -2));
eq(rude.length > 200, true);
for (const w of rude)
    for (const typed of [w.slice(0, -1), w])
        if (W.suggest(dict, {}, typed).some(s => s.toLowerCase() === w.toLowerCase() && s !== s.toUpperCase() && !lines.some(l => l.slice(0, -2) !== w && l.slice(0, -2).toLowerCase() === w.toLowerCase())))
            assert.fail("offers " + w);
n++;

// ── what it remembers ────────────────────────────────────────────────────────
let mine = {};
mine = W.learn(dict, mine, "Zorbla");
eq(best("zor", mine) === "Zorbla", false, "once is a slip");
mine = W.learn(dict, mine, "Zorbla");
eq(best("zor", mine), "Zorbla", "twice is a word");
eq(W.toLearn(dict, "The"), "the", "not the capital of a sentence");
eq(W.toLearn(dict, "color"), "", "nor what is offered another way");
eq(["a", "x9", "'", "", "a".repeat(40)].map(w => W.toLearn(dict, w)), ["", "", "", "", ""]);
eq(W.toLearn(dict, rude[0]), "", "nor what is never offered");
mine = {};
for (let i = 0; i <= W.KEEP; i++) mine["w" + "abcdefghij"[i % 10] + "x".repeat(i % 7) + String.fromCharCode(0x100 + i)] = 1 + i % 5;
const pruned = W.learn(dict, mine, "Zorbla");
eq(Object.keys(pruned).length <= W.KEEP && pruned.Zorbla === 1, true, "it does not grow for ever, and keeps the newest");

// ── the next one, and emoji ──────────────────────────────────────────────────
eq(W.next(""), ["I", "The", "Thanks"], "a sentence starts with a capital");
eq(W.next("thank")[0], "you");
eq(W.next("zorbla"), W.next(","), "after a word it has nothing for, the commonest");
eq(W.next("constructor"), W.next(","));
eq(W.next("?"), [], "and none where a word can't start");
const smiles = fs.readFileSync(dir + "/words/emoji.txt", "utf8").trim().split("\n").map(l => l.split(" "));
eq([smiles.length, new Set(smiles.flat()).size], [7, smiles.flat().length], "seven kinds of emoji, none twice");

console.log("mobile-words-test: " + n + " checks passed");
