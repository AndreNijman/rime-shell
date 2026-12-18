#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-declutter-shell-test.sh — Declutter shell in the whole running shell.
#
#  shell.qml under a headless labwc (tests/lib/headless.sh), a pointer from
#  tests/lib/vpointer.py, and the pacing log (RIME_PACING_LOG) to see which
#  surfaces map. What is asserted is what the shell does, not what its QML
#  says about itself:
#
#    * `qs ipc call declutter` reads, toggles and sets the setting, and the
#      setting lands in settings.json;
#    * with it off, a click on the frame's bottom zone opens the wallpaper
#      picker, its bottom-right corner the clipboard and its right edge the
#      quick controls (the positive control for the next point);
#    * with it on, the same three clicks open nothing, while the keybinds'
#      IPC targets still open all three;
#    * the setting survives a restart, and a fresh start with it on comes
#      up with the zones already inert;
#    * `cheatsheet-toggle` opens the shortcut sheet and closes it again, with
#      the setting on and off;
#    * the sheet gets out of the way: Escape away from its filter field clears
#      the filter, then closes it (needs wtype, else that case skips); a listed
#      shortcut's pane, a new window and the lock each close it;
#    * the shell's log has no QML warning from a file this feature touched.
#
#  Skips (status 0) without quickshell, labwc or python3.
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc python3

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

W=1920; H=1080
headless_begin
qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM
# labwc and quickshell are required above (their absence is the skip), so a
# compositor that does not come up here is a failure, not a pass.
headless_start labwc "${W}x${H}" || { echo "FAIL: the headless compositor did not start"; echo "RESULT: declutter-shell could not run"; exit 1; }

ud="$HOME/.config/rime-shell/src/user_data"; mkdir -p "$ud" "$HOME/.cache/rime-shell"
settings="$ud/settings.json"
printf '{"animDuration":0,"motionScale":1,"reduceMotion":true}' > "$settings"
headless_rime_palette dark
log="$HEADLESS_W/shell.log"

start_shell() {
    : > "$log"
    RIME_PACING_LOG=1 quickshell -p "$root/shell.qml" > "$log" 2>&1 &
    qs=$!
    local _
    for _ in $(seq 1 120); do grep -q "Configuration Loaded" "$log" && break; sleep 0.25; done
    grep -q "Configuration Loaded" "$log" || { echo "RESULT: the shell did not load"; tail -20 "$log"; exit 1; }
    sleep 2
}
stop_shell() { kill "$qs" 2>/dev/null; wait "$qs" 2>/dev/null; qs=""; }
ipc() { quickshell -p "$root/shell.qml" ipc call "$@" 2>/dev/null; }
# The number of times a surface has mapped so far.
maps() { grep -c "pacing: $1 mapped=true" "$log" | tr -d ' '; }
# is_open <name>: mapped more often than unmapped.
is_open() { [ "$(maps "$1")" -gt "$(grep -c "pacing: $1 mapped=false" "$log" | tr -d ' ')" ]; }
click() { python3 "$here/lib/vpointer.py" "$W" "$H" click "$1" "$2" >/dev/null 2>&1; sleep 1; }
saved() {   # saved: what settings.json says about declutterShell
    python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("declutterShell", "unset"))' "$settings" 2>/dev/null
}
saved_becomes() { local _; for _ in $(seq 1 20); do [ "$(saved)" = "$1" ] && return 0; sleep 0.25; done; return 1; }
park() { python3 "$here/lib/vpointer.py" "$W" "$H" move $((W / 2)) $((H / 2)) >/dev/null 2>&1; sleep 0.5; }

# The frame's three zones: the bottom strip's centre, its right corner, and
# the right strip's middle. Each click is one pixel inside the screen edge.
zones=("wallpaper $((W / 2)) $((H - 1))" "clipboard $((W - 20)) $((H - 1))" "quick $((W - 1)) $((H / 2))")

# A click on each zone opens (expect=open) or does not open (expect=inert) its surface.
check_zones() {   # check_zones open|inert <label>
    local z name x y before
    for z in "${zones[@]}"; do
        read -r name x y <<<"$z"
        park
        before="$(maps "$name")"
        click "$x" "$y"
        if [ "$1" = open ]; then
            [ "$(maps "$name")" -gt "$before" ] && ok "$2: a click on the $name zone opens it" \
                || bad "$2: a click on the $name zone opened nothing"
        else
            [ "$(maps "$name")" = "$before" ] && ok "$2: a click on the $name zone opens nothing" \
                || bad "$2: a click on the $name zone opened it"
        fi
        park
        is_open "$name" && ipc "$name-toggle" toggle >/dev/null
        sleep 0.7
    done
}

start_shell

# ── off ──────────────────────────────────────────────────────────────────────
[ "$(ipc declutter state)" = false ] && ok "off at start: declutter state says false" \
    || bad "off at start: declutter state says '$(ipc declutter state)'"
check_zones open "off"

ipc cheatsheet-toggle toggle >/dev/null; sleep 1
is_open cheatsheet && ok "off: cheatsheet-toggle opens the shortcut sheet" || bad "off: the shortcut sheet did not open"
ipc cheatsheet-toggle toggle >/dev/null; sleep 1
is_open cheatsheet && bad "off: a second cheatsheet-toggle left the sheet open" \
    || ok "off: a second cheatsheet-toggle closes it"

# ── on, live ─────────────────────────────────────────────────────────────────
[ "$(ipc declutter toggle)" = true ] && ok "declutter toggle turns it on and says so" \
    || bad "declutter toggle said '$(ipc declutter state)'"
saved_becomes True && ok "on: settings.json says declutterShell true" || bad "on: settings.json says $(saved)"
check_zones inert "on"

for t in "wallpaper wallpaper-toggle" "clipboard clipboard-toggle" "quick quick-toggle"; do
    read -r name target <<<"$t"
    before="$(maps "$name")"
    ipc "$target" toggle >/dev/null; sleep 1
    [ "$(maps "$name")" -gt "$before" ] && ok "on: the $target keybind's target still opens $name" \
        || bad "on: $target opened nothing"
    ipc "$target" toggle >/dev/null; sleep 0.7
done

ipc cheatsheet-toggle toggle >/dev/null; sleep 1
is_open cheatsheet && ok "on: cheatsheet-toggle opens the shortcut sheet" || bad "on: the shortcut sheet did not open"
ipc cheatsheet-toggle toggle >/dev/null; sleep 1

# ── a restart ────────────────────────────────────────────────────────────────
stop_shell
start_shell
[ "$(ipc declutter state)" = true ] && ok "after a restart the setting is still on" \
    || bad "after a restart declutter state says '$(ipc declutter state)'"
check_zones inert "on after a restart"

[ "$(ipc declutter set false)" = false ] && ok "declutter set false turns it off" || bad "declutter set false failed"
saved_becomes False && ok "off: settings.json says declutterShell false" || bad "off: settings.json says $(saved)"
check_zones open "off again"

# ── the shortcut sheet gets out of the way ──────────────────────────────────
# Escape from somewhere other than the filter field: type into the filter, Tab
# to the close button, Escape clears the filter, Escape again closes.
if command -v wtype >/dev/null 2>&1; then
    ipc cheatsheet-toggle toggle >/dev/null; sleep 1
    wtype -k Shift_L; sleep 0.3                      # the first key of a session is lost
    wtype zz; sleep 0.3; wtype -k Tab; sleep 0.3; wtype -k Escape; sleep 0.8
    is_open cheatsheet && ok "Escape off the filter field clears the filter first" \
        || bad "Escape off the filter field closed the sheet with a filter in it"
    wtype -k Escape; sleep 1
    is_open cheatsheet && bad "a second Escape off the filter field left the sheet open" \
        || ok "a second Escape, off the filter field, closes the sheet"
else
    echo "  SKIP  Escape off the filter field: wtype is not installed"
fi
# Each case below starts from the sheet closed, whatever the one before left.
sheet_closed() { is_open cheatsheet && { ipc cheatsheet-toggle toggle >/dev/null; sleep 1; }; }
# A shortcut it lists opens its surface in front, not behind it.
sheet_closed
ipc cheatsheet-toggle toggle >/dev/null; sleep 1
is_open cheatsheet || bad "the sheet did not open for the next case"
ipc notification-toggle toggle >/dev/null; sleep 1
is_open cheatsheet && bad "a listed shortcut (SUPER+N) opened its pane behind the sheet" \
    || ok "a listed shortcut (SUPER+N) closes the sheet and opens its pane"
ipc notification-toggle toggle >/dev/null; sleep 0.7
# A shortcut that starts an app (SUPER+T): another window becoming the active
# one closes the sheet. A second quickshell with a plain window stands in for
# the app.
sheet_closed
ipc cheatsheet-toggle toggle >/dev/null; sleep 1
printf 'import Quickshell\nFloatingWindow { visible: true; implicitWidth: 300; implicitHeight: 200 }\n' > "$HEADLESS_W/app.qml"
quickshell -p "$HEADLESS_W/app.qml" >"$HEADLESS_W/app.log" 2>&1 &
app=$!
for _ in $(seq 1 40); do is_open cheatsheet || break; sleep 0.25; done   # the app takes a while to map
is_open cheatsheet && bad "a new window appeared and the sheet stayed over it" \
    || ok "a new window (a launched app) closes the sheet"
kill "$app" 2>/dev/null; wait "$app" 2>/dev/null; sleep 0.5
# The lock closes it, and the unlock does not bring it back. Last: nothing
# here unlocks a headless session.
sheet_closed
ipc cheatsheet-toggle toggle >/dev/null; sleep 1
is_open cheatsheet || bad "the sheet did not open for the lock case"
ipc lockscreen lock >/dev/null; sleep 2
is_open cheatsheet && bad "the sheet stayed open under the lock" || ok "locking closes the shortcut sheet"

errs="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E 'ReferenceError|TypeError|Unable to assign|is not a function' \
        | grep -E 'Border|QuickSettings|DashTabBar|DashMoreMenu|CheatSheet|NavPane|SettingsHost|IpcManager|ClockCard|DashStats|PowerLinkRow' || true)"
[ -z "$errs" ] && ok "the log has no warning from a file Declutter shell touches" \
    || bad "warnings: $(head -3 <<<"$errs" | tr '\n' '|')"

echo "passed=$pass failed=$fail"
if [ "$fail" -eq 0 ]; then echo "RESULT: Declutter shell toggles, persists, and quiets the frame"
else echo "RESULT: Declutter shell's shell-level behaviour is broken"; fi
[ "$fail" -eq 0 ]
