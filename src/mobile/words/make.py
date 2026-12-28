#!/usr/bin/env python3
"""make.py <en_GB_wordlist.combined.gz>: writes en.txt, the words the phone's keyboard suggests.

The source is the Android Open Source Project's dictionary (NOTICE):
    platform/packages/inputmethods/LatinIME, dictionaries/en_GB_wordlist.combined.gz

One line a word: the word, then how common it is as two hex digits. Two are
never offered: 00 is known, and left alone; 01 is another country's spelling,
and ours is offered for it. In the order of
the words in small letters, so words.js can search the text as it is and
nothing has to be taken apart when the keyboard opens.
"""
import gzip
import pathlib
import re
import sys

LEAST = 60      # 58,000 words; under it are names and rarities
# How it is written in Australia, where the list has both ways.
OUR = "col fav hon lab neighb behavi harb hum flav rum savi endeav od vap arm parl vig".split()
KEEP = {"prize", "prized", "prizes", "size", "sized", "sizes", "humorous", "humorously", "laboratory", "laboratories",
        "laborious", "honorary", "coloration", "vaporise", "vigorous", "vigorously", "rigorous",
        "filed", "filing", "tiled", "tiling", "miler", "milers"}
HERE = {"arvo": 90, "servo": 90, "brekkie": 85, "barbie": 90, "ute": 90, "utes": 70, "esky": 80, "Woolies": 90, "Coles": 100, "Bunnings": 95,
        "Medicare": 100, "Centrelink": 90, "uni": 110, "footy": 100, "maccas": 85, "Maccas": 85, "togs": 80, "doona": 80, "smoko": 75, "tradie": 85,
        "tradies": 80, "Fremantle": 100, "Freo": 85, "Wellard": 75, "Rockingham": 90, "Kwinana": 80, "Mandurah": 85, "Joondalup": 85, "WhatsApp": 110,
        "email": 125, "emails": 110, "okay": 125, "ok": 125, "OK": 120, "yeah": 125, "haha": 105, "lol": 100, "selfie": 85, "app": 120, "apps": 115,
        "wifi": 105, "Bluetooth": 105, "Linux": 105, "Rime": 90}


def ours(w):
    """The other spelling of an American one, or None."""
    if w.lower() in KEEP:
        return None
    for r in OUR:
        if w.lower().startswith(r + "or"):
            return w[:len(r)] + "our" + w[len(r) + 2:]
    for a, b in ((r"^(cent|theat|lit|fib|calib|somb|sab|spect)er(s?)$", r"\1re\2"), (r"^center(ed|ing)$", None),
                 (r"iz(e|ed|es|ing|er|ers|ation|ations|ational)$", r"is\1"), (r"yz(e|ed|es|ing|er|ers)$", r"ys\1"),
                 (r"([aeiou]l)(ed|ing|er|ers)$", r"\1l\2"), (r"^(def|off|lic)ense(s?)$", r"\1ence\2")):
        if b and re.search(a, w):
            return re.sub(a, b, w)
    return None


def main():
    words, rude, theirs = {}, set(), set()
    for line in gzip.open(sys.argv[1], "rt", encoding="utf-8"):
        m = re.match(r" word=([^,]+),f=(\d+)(.*)", line)
        if not m or "not_a_word" in m[3] or not re.fullmatch(r"[^\W\d_]+(['’-][^\W\d_]+)*'?", m[1]):
            continue
        words[m[1]] = int(m[2])
        if "offensive" in m[3]:
            rude.add(m[1])
    for w, f in HERE.items():
        words[w] = max(f, words.get(w, 0))
    for w in list(words):
        o = ours(w)
        if o and words.get(o, 0) >= 40 and words[w] >= LEAST:
            words[o] = max(words[o], words[w])
            theirs.add(w)
    out = [(w.lower(), w, 0 if w in rude else 1 if w in theirs else f) for w, f in words.items() if f >= LEAST]
    out.sort()
    here = pathlib.Path(__file__).resolve().parent
    (here / "en.txt").write_text("".join("%s%02x\n" % (w, f) for _, w, f in out), encoding="utf-8")


if __name__ == "__main__":
    main()
