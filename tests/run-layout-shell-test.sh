#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-layout-shell-test.sh — the layout in the whole running shell.
#
#  shell.qml under a headless labwc (tests/lib/headless.sh), a pointer from
#  tests/lib/vpointer.py, and the pacing log (RIME_PACING_LOG) to see which
#  surfaces map. What is asserted is what the shell does, not what its QML
#  says about itself:
#
#    * a click on a quick settings tile that has a chevron switches it, as one
#      without does: Do Not Disturb on, off, on, and Caffeine as the control. (A
#      handler over the tile once took every press, so five tiles did nothing;
#      the suites that called the tile's signal could not see it.);
#    * a click on the frame opens nothing, while the keybinds' IPC targets open
#      the wallpaper picker, the clipboard and the volume and brightness panel;
#    * `cheatsheet-toggle` opens the shortcut sheet and closes it again;
#    * the sheet gets out of the way: Escape away from its filter field clears
#      the filter, then closes it (needs wtype, else that case skips); a listed
#      shortcut's pane, a new window and the lock each close it;
#    * the shell's log has no QML warning from a file this touches.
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
headless_begin; headless_unstub notify-send
qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM
# labwc and quickshell are required above (their absence is the skip), so a
# compositor that does not come up here is a failure, not a pass.
headless_start labwc "${W}x${H}" || { echo "FAIL: the headless compositor did not start"; echo "RESULT: layout-shell could not run"; exit 1; }

ud="$HOME/.config/rime-shell/src/user_data"; mkdir -p "$ud" "$HOME/.cache/rime-shell"
settings="$ud/settings.json"
printf '{"barStyle":"classic","lookVersion":1,"animDuration":0,"motionScale":1,"reduceMotion":true}' > "$settings"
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
ipc() { quickshell -p "$root/shell.qml" ipc call "$@" 2>/dev/null; }
# The number of times a surface has mapped so far.
maps() { grep -c "pacing: $1 mapped=true" "$log" | tr -d ' '; }
# is_open <name>: mapped more often than unmapped.
is_open() { [ "$(maps "$1")" -gt "$(grep -c "pacing: $1 mapped=false" "$log" | tr -d ' ')" ]; }
click() { python3 "$here/lib/vpointer.py" "$W" "$H" click "$1" "$2" >/dev/null 2>&1; sleep 1; }
park() { python3 "$here/lib/vpointer.py" "$W" "$H" move $((W / 2)) $((H / 2)) >/dev/null 2>&1; sleep 0.5; }

start_shell

# ── the tiles, clicked ───────────────────────────────────────────────────────
# A tile is found by its place: Home's grid at 1920x1080 is two columns in the
# right-hand card, tiles 100x72 with 6 between them.
press() { python3 "$here/lib/vpointer.py" "$W" "$H" move $(($1 - 4)) "$2" wait 120 move "$1" "$2" wait 150 down wait 80 up wait 500 >/dev/null 2>&1; }
ipc dashboard-home toggle >/dev/null; sleep 2
before="$(ipc caffeine state)"; press 1215 360; after="$(ipc caffeine state)"
[ "$before" = false ] && [ "$after" = true ] && ok "a click on Caffeine turns it on (the control)" \
    || bad "a click on Caffeine: $before, then $after"
# Do Not Disturb by what it does: whether a notification shows.
if command -v notify-send >/dev/null 2>&1; then
    toasts() {   # does a notification sent now show?
        local n; n="$(maps right-panel)"
        notify-send -t 600 "layout test" "$1"; sleep 1.5
        if [ "$(maps right-panel)" -gt "$n" ]; then echo shown; ipc notification-toggle toggle >/dev/null; sleep .8
            ipc notification-toggle toggle >/dev/null; sleep .8; ipc dashboard-home toggle >/dev/null; sleep 1.5
        else echo silent; fi
    }
    seq="$(toasts one)"; press 1215 443; seq="$seq $(toasts two)"; press 1215 443; seq="$seq $(toasts three)"
    [ "$seq" = "shown silent shown" ] && ok "a click on Do Not Disturb silences notifications, a second lets them back" \
        || bad "notifications before, during and after Do Not Disturb by its tile: $seq (want shown silent shown)"
else
    echo "  SKIP  Do Not Disturb by its tile: notify-send is not installed"
fi
ipc dashboard-home toggle >/dev/null; sleep 1

# ── the frame ────────────────────────────────────────────────────────────────
for z in "wallpaper $((W / 2)) $((H - 1))" "clipboard $((W - 20)) $((H - 1))" "quick $((W - 1)) $((H / 2))"; do
    read -r name x y <<<"$z"
    park; before="$(maps "$name")"; click "$x" "$y"
    [ "$(maps "$name")" = "$before" ] && ok "a click on the frame does not open $name" \
        || bad "a click on the frame opened $name"
done
for t in "wallpaper wallpaper-toggle" "clipboard clipboard-toggle" "quick quick-toggle"; do
    read -r name target <<<"$t"
    before="$(maps "$name")"
    ipc "$target" toggle >/dev/null; sleep 1
    [ "$(maps "$name")" -gt "$before" ] && ok "the $target keybind's target still opens $name" \
        || bad "$target opened nothing"
    ipc "$target" toggle >/dev/null; sleep 0.7
done

ipc cheatsheet-toggle toggle >/dev/null; sleep 1
is_open cheatsheet && ok "cheatsheet-toggle opens the shortcut sheet" || bad "the shortcut sheet did not open"
ipc cheatsheet-toggle toggle >/dev/null; sleep 1

is_open cheatsheet && bad "a second cheatsheet-toggle left the sheet open" \
    || ok "a second cheatsheet-toggle closes it"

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
        | grep -E 'Border|QuickSettings|RightPanel|ShellState|DashTabBar|DashMoreMenu|CheatSheet|NavPane|SettingsHost|IpcManager|ClockCard|DashStats|PowerLinkRow' || true)"
[ -z "$errs" ] && ok "the log has no warning from a file the layout touches" \
    || bad "warnings: $(head -3 <<<"$errs" | tr '\n' '|')"

echo "passed=$pass failed=$fail"
if [ "$fail" -eq 0 ]; then echo "RESULT: the tiles, the frame and the shortcut sheet work"
else echo "RESULT: the layout is broken in the running shell"; fi
[ "$fail" -eq 0 ]
