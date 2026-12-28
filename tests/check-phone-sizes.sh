#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-phone-sizes.sh — every size the phone's screens take from PhoneLook
#  (PhoneLook.corner.control, PhoneLook.text.row) is one it has.
#
#  They are the members of a plain object, so a wrong name is no error in QML:
#  it is undefined, and the text or the corner it was for comes out as nothing.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

scan() {   # scan <root>: one line for each name that is not there; fails if it finds no list
    python3 - "$1" <<'PY'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1]) / "src"
look = re.sub(r"//.*", "", (root / "theme/PhoneLook.qml").read_text())
has = {}
for kind in ("corner", "text"):
    m = re.search(r"property var %s: \(\{(.*?)\}\)" % kind, look, re.S)
    if not m: sys.exit("PhoneLook has no list called " + kind)
    has[kind] = set(re.findall(r"(\w+):", m[1]))
for f in sorted(root.rglob("*.qml")):
    for kind, name in re.findall(r"\bPhoneLook\.(corner|text)\.(\w+)", f.read_text()):
        if name not in has[kind]: print(f"{f.relative_to(root)}: no {kind} is called {name}")
PY
}

failed=0
if found="$(scan .)" && [ -z "$found" ]; then echo "  ok   every size has its name"; else echo "  FAIL $found"; failed=1; fi

t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
mkdir -p "$t/src/theme"; cp src/theme/PhoneLook.qml "$t/src/theme/"
echo 'Item { property real r: PhoneLook.corner.nosuch }' > "$t/src/A.qml"
if [ -n "$(scan "$t")" ]; then echo "  ok   self-test a name that is not there: caught"; else echo "  FAIL self-test: a wrong name got past"; failed=1; fi
exit $failed
