#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-super-drag-test.sh — SUPER+drag moves the windows the shell draws itself.
#
#  Settings and the notepad are layer surfaces: no compositor moves them, so
#  they move themselves (components/SuperDrag). The real shell under a headless
#  labwc, SUPER held by wtype, the pointer from tests/lib/vpointer.py:
#
#    * the notepad moves by its text, holding the keyboard or resting, and by
#      exactly the distance the pointer went;
#    * without SUPER the same drag over the text moves nothing;
#    * Settings moves by its page, in the new look and in the classic one.
#
#  What Hyprland does with the press before it gets here is rime-os's
#  (rime/keybindings.lua, tests/test-rime-hypr-super-drag.sh).
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wtype python3

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

staged="$root/.super-drag-test.qml"
pid=""
cleanup() { [ -n "$pid" ] && kill "$pid" 2>/dev/null; rm -f "$staged"; headless_cleanup; }
trap cleanup EXIT INT TERM
headless_begin
printf '{"barStyle":"drift","animDuration":0,"motionScale":1,"reduceMotion":true}' > "$HOME/.config/rime-shell/src/user_data/settings.json"
headless_start labwc 1920x1080 || exit 0
cp "$here/super-drag-test.qml" "$staged"
log="$HEADLESS_W/drag.log"
quickshell -p "$staged" > "$log" 2>&1 & pid=$!
for _ in $(seq 1 80); do grep -q "Configuration Loaded\|Failed to load" "$log" && break; sleep 0.25; done
grep -q "Configuration Loaded" "$log" || { echo "FAIL: the windows never loaded"; tail -20 "$log"; exit 1; }

call() { quickshell -p "$staged" ipc call test "$@" 2>/dev/null; }
vp()   { python3 "$here/lib/vpointer.py" 1920 1080 "$@"; }
vp wait 10 2>/dev/null || { echo "SKIP: no virtual pointer in this compositor"; exit 0; }

# drag X1 Y1 X2 Y2: with SUPER down before the press and until after the release
super_drag() {
    wtype -M logo -s 1800 -m logo & local w=$!
    sleep 0.4
    vp move "$1" "$2" wait 60 down wait 250 move $((($1 + $3) / 2)) $((($2 + $4) / 2)) wait 60 move "$3" "$4" wait 60 up
    wait "$w"; sleep 0.3
}
# moved NAME WHICH DX DY: WHICH went that far since `before`
moved() {
    local x y w h; read -r x y w h <<<"$(call "$2")"
    if [ "$((x - bx)) $((y - by)) $w $h" = "$3 $4 $bw $bh" ]; then ok "$1"
    else bad "$1: it went $((x - bx)),$((y - by)), want $3,$4"; fi
}
before() { read -r bx by bw bh <<<"$(call "$1")"; }

wtype -k Shift_L; sleep 0.3          # the first wtype key of a session is lost
call pad >/dev/null; sleep 1
before padAt
vp drag $((bx + 200)) $((by + 150)) $((bx + 320)) $((by + 190)); sleep 0.3
moved "without SUPER a drag over the notepad's text moves nothing" padAt 0 0
super_drag $((bx + 200)) $((by + 150)) $((bx + 80)) $((by + 190))
moved "SUPER+drag over its text moves the notepad" padAt -120 40
vp click 30 1000; sleep 0.6
[ "$(call holding)" = false ] && ok "a click beside it leaves the notepad resting" || bad "the notepad is not resting"
before padAt
# labwc reports no modifiers of a virtual keyboard to a surface that gets the
# keys while SUPER is already down, so here it goes down right after the press.
(sleep 0.35; wtype -M logo -s 900 -m logo) &
vp move $((bx + 200)) $((by + 150)) wait 60 down wait 700 move $((bx + 240)) $((by + 120)) wait 60 move $((bx + 290)) $((by + 90)) wait 60 up
wait $!; sleep 0.3
moved "SUPER+drag moves a resting notepad as far as the pointer went" padAt 90 -60
call padClose >/dev/null; sleep 0.5

for look in drift classic; do
    call look "$look" >/dev/null; sleep 0.5
    call settings >/dev/null; sleep 1.5
    before settingsAt
    vp drag $((bx + bw / 2 + 60)) $((by + bh - 40)) $((bx + bw / 2)) $((by + bh - 90)); sleep 0.3
    moved "$look: without SUPER a drag over the page does not move Settings" settingsAt 0 0
    super_drag $((bx + bw / 2)) $((by + bh / 2)) $((bx + bw / 2 - 150)) $((by + bh / 2 + 70))
    moved "$look: SUPER+drag over the page moves Settings" settingsAt -150 70
    call settingsClose >/dev/null; sleep 1
done

errs="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E "TypeError|ReferenceError|Binding loop|Cannot assign|Unable to assign" | sort -u | head)"
[ -z "$errs" ] && ok "no script errors" || bad "script errors: $errs"
echo "super-drag: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
