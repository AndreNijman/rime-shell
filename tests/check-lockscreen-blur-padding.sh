#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-lockscreen-blur-padding.sh — every full-screen blur keeps its edges.
#
#  The lock screen paints a fallback gradient (dark at the top, Theme.active at
#  the bottom) and blurs the wallpaper over it. With MultiEffect's default
#  autoPaddingEnabled the blur sampled transparent pixels off the screen, the
#  wallpaper's outer ~48 px faded out, and the gradient showed through as a
#  light frame round every output (white with a #ffffff accent). The fix is
#  `autoPaddingEnabled: false` on that blur.
#
#  The pixels are measured by tests/run-lockscreen-edges-test.sh, which needs
#  quickshell and a compositor, so it cannot run on this repo's CI runner; the
#  NixOS VM check greet-lock-edges in rime-os measures the shipped lock in CI
#  once its pinned Shell carries the fix. This is what CI here CAN prove: every
#  MultiEffect with `blurEnabled: true` in src/windows/*.qml (the full-screen
#  surfaces) sets `autoPaddingEnabled: false`, and there is at least one such
#  blur, so an empty scan cannot pass. A self-test removes the line from a copy
#  of Lockscreen.qml and requires the check to catch it.
#
#  Run from anywhere: ./tests/check-lockscreen-blur-padding.sh
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pass=0; fail=0
ok()  { echo "  ok   $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL $1${2:+  — $2}"; fail=$((fail + 1)); }

command -v python3 >/dev/null 2>&1 || { echo "FATAL: python3 is required" >&2; exit 2; }

# scan FILE...: one line per blur MultiEffect, "<file>:<line> padded|UNPADDED".
scan() {
    python3 - "$@" <<'PY'
import re, sys
for path in sys.argv[1:]:
    src = open(path, encoding="utf-8").read()
    # Comments out, so a sentence about the property cannot satisfy the check.
    code = re.sub(r"/\*.*?\*/", lambda m: re.sub(r"[^\n]", " ", m.group(0)), src, flags=re.S)
    code = re.sub(r"//[^\n]*", "", code)
    for m in re.finditer(r"\bMultiEffect\s*\{", code):
        depth, i = 1, m.end()
        while depth and i < len(code):
            depth += {"{": 1, "}": -1}.get(code[i], 0)
            i += 1
        body = code[m.end():i - 1]
        # Only the effect's own properties, not those of a nested object.
        own, d = [], 0
        for ch in body:
            d += {"{": 1, "}": -1}.get(ch, 0)
            own.append(ch if d == 0 or ch == "}" else " ")
        own = "".join(own)
        if not re.search(r"^\s*blurEnabled\s*:\s*true\b", own, re.M):
            continue
        padded = re.search(r"^\s*autoPaddingEnabled\s*:\s*false\b", own, re.M)
        line = code.count("\n", 0, m.start()) + 1
        print(f"{path}:{line} {'padded' if padded else 'UNPADDED'}")
PY
}

echo "── the shipped full-screen surfaces ──"
mapfile -t files < <(ls "$root"/src/windows/*.qml)
[ "${#files[@]}" -gt 0 ] || { bad "src/windows has QML files"; echo; echo "check-lockscreen-blur-padding: passed=$pass failed=$fail"; exit 1; }
out="$(scan "${files[@]}")" || { bad "the scan ran" "python3 failed"; out=""; }
n=$(printf '%s\n' "$out" | grep -c ' padded$\| UNPADDED$')
[ "$n" -ge 1 ] && ok "found $n full-screen blur(s) to check" || bad "found a full-screen blur to check" "none: the scan is empty"
grep -q "^$root/src/windows/Lockscreen.qml:" <<<"$out" \
    && ok "the lock screen's wallpaper blur is among them" \
    || bad "the lock screen's wallpaper blur is among them"
while IFS= read -r l; do
    [ -n "$l" ] || continue
    where="${l% *}"; where="${where#"$root/"}"
    case "$l" in
        *" padded")   ok "$where: autoPaddingEnabled: false" ;;
        *" UNPADDED") bad "$where: autoPaddingEnabled: false" "the blur pads, so its edges fade over the gradient" ;;
    esac
done <<<"$out"

echo "── self-test: the line removed from a copy of Lockscreen.qml is caught ──"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
sed '/^ *autoPaddingEnabled: false$/d' "$root/src/windows/Lockscreen.qml" > "$tmp/Lockscreen.qml"
removed=$(( $(wc -l < "$root/src/windows/Lockscreen.qml") - $(wc -l < "$tmp/Lockscreen.qml") ))
if [ "$removed" -ge 1 ] && grep -q ' UNPADDED$' < <(scan "$tmp/Lockscreen.qml"); then
    ok "self-test: removing $removed line(s) makes the scan report UNPADDED"
else
    bad "self-test: removing the line makes the scan report UNPADDED" "removed $removed line(s)"
fi
# …and a comment that names the property does not count as setting it.
sed 's|^\( *\)autoPaddingEnabled: false$|\1// autoPaddingEnabled: false|' "$root/src/windows/Lockscreen.qml" > "$tmp/Lockscreen.qml"
if grep -q ' UNPADDED$' < <(scan "$tmp/Lockscreen.qml"); then
    ok "self-test: the line commented out is reported UNPADDED"
else
    bad "self-test: the line commented out is reported UNPADDED"
fi

printf '\ncheck-lockscreen-blur-padding: passed=%d failed=%d\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
