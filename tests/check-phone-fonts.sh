#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-phone-fonts.sh — the phone's letters come from the files here
#
#  Qt finds a font by its family name, so a Figtree of the system's can stand in
#  for the one the shell loaded. The usual one is variable: its letters are pieces
#  that overlap, and Qt draws a notch where they do. So each file here has a name
#  no other font has, and is not variable.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

scan() {   # scan <file...>: one line for each fault
    python3 - "$@" <<'PY'
import struct, sys
for path in sys.argv[1:]:
    data = open(path, "rb").read()
    tables = {data[12 + 16 * i:16 + 16 * i]: struct.unpack(">II", data[20 + 16 * i:28 + 16 * i])
              for i in range(struct.unpack(">H", data[4:6])[0])}
    if b"fvar" in tables: print(path + ": a variable font")
    at = tables[b"name"][0]
    count, text = struct.unpack(">HH", data[at + 2:at + 6])
    names = {}
    for i in range(count):
        platform, _, _, what, size, off = struct.unpack(">6H", data[at + 6 + 12 * i:at + 18 + 12 * i])
        if platform == 3: names[what] = data[at + text + off:at + text + off + size].decode("utf-16-be")
    family = names.get(16, names.get(1, ""))
    if family != "Rime Figtree": print(f"{path}: called {family!r}, not 'Rime Figtree'")
PY
}

failed=0
fonts=(src/mobile/fonts/*.ttf)
if [ "${#fonts[@]}" -ge 3 ] && found="$(scan "${fonts[@]}")" && [ -z "$found" ]; then
    echo "  ok   the phone's fonts have a name of their own, and are not variable"
else
    echo "  FAIL ${found:-no fonts found}"; failed=1
fi

# The check itself: the same file under the name it came with.
tmp="$(mktemp)"; trap 'rm -f "$tmp"' EXIT
python3 - "${fonts[0]}" "$tmp" <<'PY'
import sys
data = open(sys.argv[1], "rb").read()
open(sys.argv[2], "wb").write(data.replace("Rime Figtree".encode("utf-16-be"), "Some Figtree".encode("utf-16-be")))
PY
if [ -n "$(scan "$tmp")" ]; then echo "  ok   another name is found out"; else echo "  FAIL another name passes"; failed=1; fi
exit "$failed"
