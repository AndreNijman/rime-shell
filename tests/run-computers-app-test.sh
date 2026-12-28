#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-computers-app-test.sh: Rime Computers (app-computers.qml), driven by a
#  finger.
#
#  The app in its own window under a headless labwc at 1080x2230, scale 2.5:
#  the room the phone's shell gives an app. Taps and drags go in through the touchscreen of
#  tests/mobile-touch-shim.c; there is no pointer. tests/computers-link-fake.py
#  stands in for rime-computers-link and writes down every command it is given,
#  which is what this asserts: what a finger on a screen asked the helper for.
#
#    * the passcode is chosen, asked for again, and never in the app's log
#    * the computers, and an approval answered with the fingerprint shown
#    * an approval longer than its card can only be allowed from its own page,
#      and one that has just changed is not answered by a tap already landing
#    * an agent's page: its output, a reply, a stop that asks twice
#    * the terminal: its size, typing, a drag that scrolls; the touchpad: one
#      finger moves, two scroll, a held button is let go
#    * back, by its button and by Alt+Left
#    * in the phone's own shell: its icon, its keyboard, the swipe from the
#      side, and nothing drawn while nothing changes
#
#  `alone` or `phone` runs the first part or the last by itself.
#  SHOTS=<dir> keeps a picture of every screen. RIME_TOUCH_SHIM as in
#  run-mobile-shell-test.sh.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 wtype node

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

real_labwc="$(command -v labwc)"
headless_begin
W="$HEADLESS_W"
qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM

shim="${RIME_TOUCH_SHIM:-}"
if [ -z "$shim" ]; then
    wl="$(pkg-config --list-all 2>/dev/null | awk '/^wlroots-0/ {print $1; exit}')"
    [ -n "$wl" ] && command -v "${CC:-cc}" >/dev/null || { echo "SKIP: no compiler and wlroots headers to build the touchscreen with"; exit 0; }
    shim="$W/touch-shim.so"
    # shellcheck disable=SC2046  # pkg-config's answer is words
    "${CC:-cc}" -shared -fPIC -O1 -DWLR_USE_UNSTABLE -o "$shim" "$here/mobile-touch-shim.c" \
        $(pkg-config --cflags --libs "$wl" wayland-server pixman-1) -ldl || { echo "FAIL: the touch shim did not compile"; exit 1; }
fi
mkfifo "$W/touch" "$W/say"
mkdir "$W/labwc"
cp "$root/dots-extra/mobile/labwc/rc.xml" "$root/dots-extra/mobile/labwc/environment" "$W/labwc/"
export RIME_TOUCH_FIFO="$W/touch"
cat > "$W/bin/labwc" <<LAB
#!/bin/sh
export LD_PRELOAD="$shim"
exec "$real_labwc" -C "$W/labwc" "\$@"
LAB
chmod +x "$W/bin/labwc"

headless_rime_palette dark
export LC_ALL=C.UTF-8 RIME_SHELL_DIR="$root"
export FAKE_LINK_LOG="$W/asked" FAKE_LINK_SAY="$W/say"
FAKE_LINK_NOW="$(date +%s%3N)"; export FAKE_LINK_NOW
export RIME_COMPUTERS_LINK="${RIME_COMPUTERS_LINK:-$here/computers-link-fake.py}"
: > "$W/asked"

headless_start labwc 1080x2230 || exit 0
rr="$(headless_real_wlr_randr)"
"$rr" --output HEADLESS-1 --scale 2.5; sleep 0.3

# ── talking to it ────────────────────────────────────────────────────────────
# Positions are in the app's own units: a 432x892 window.
u() { local a=(); for v in "$@"; do case "$v" in [0-9]*) a+=("$(awk -v v="$v" 'BEGIN { printf "%.1f", v * 2.5 }')") ;; *) a+=("$v") ;; esac; done; echo "${a[@]}"; }
t() { # shellcheck disable=SC2046  # words
    python3 "$here/lib/vtouch.py" "$W/touch" 1080x2230 $(u "$@"); }
# Times are not lengths: these take them apart.
hold()  { python3 "$here/lib/vtouch.py" "$W/touch" 1080x2230 hold "$(u "$1")" "$(u "$2")" "$3"; }
swipe() { # shellcheck disable=SC2046
    python3 "$here/lib/vtouch.py" "$W/touch" 1080x2230 swipe $(u "$1" "$2" "$3" "$4") "$5" "${6:-0}"; }
state() { "$root/bin/rime-computers" ipc call computers status 2>/dev/null; }
is() { state | python3 -c 'import json,sys
try: s = json.load(sys.stdin)
except ValueError: sys.exit(1)
sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
until_() {
    local end=$(( $(date +%s%N) + $1 * 1000000000 )); shift
    until "$@"; do [ "$(date +%s%N)" -lt "$end" ] || return 1; sleep 0.05; done
}
want() { if until_ 5 is "not s['moving'] and ($2)"; then ok "$1"; else bad "$1 (state: $(state))"; fi; }
page() { want "$1" "s['pages'][-1] == '$2'"; }
mark=0
fresh() { mark=$(wc -l < "$W/asked"); }
# asked <python expression over v>: some command since `fresh` satisfies it
got() { tail -n +$((mark + 1)) "$W/asked" | python3 -c 'import json,sys
sys.exit(0 if any(eval(sys.argv[1], {"v": v}) for v in map(json.loads, sys.stdin)) else 1)' "$1"; }
asked() { if until_ 4 got "$2"; then ok "$1"; else bad "$1 (asked: $(tail -n +$((mark + 1)) "$W/asked" | tail -5 | tr '\n' ' '))"; fi; }
never() { sleep 0.4; if got "$2"; then bad "$1"; else ok "$1"; fi; }
# press <name>: tap the thing a screen reader calls that
place() { "$root/bin/rime-computers" ipc call computers where "$1" 2>/dev/null | python3 -c 'import json,sys
try: w = json.load(sys.stdin)
except ValueError: sys.exit(1)
if not w or not w["on"]: sys.exit(1)
print(round(w["x"]), round(w["y"]))'; }
press() {
    local at
    until_ 4 place "$1" >/dev/null || { bad "there is nothing to press called \"$1\" (state: $(state))"; echo "run-computers-app-test: stopped, passed=$pass failed=$fail"; exit 1; }
    at="$(place "$1")"
    # shellcheck disable=SC2086  # two words
    t tap $at; sleep 0.1; }
say_() { printf '%s\n' "$1" > "$W/say"; }
shot() { [ -n "${SHOTS:-}" ] && command -v grim >/dev/null && { mkdir -p "$SHOTS"; sleep 0.45; PATH="${PATH#"$W/bin:"}" grim "$SHOTS/$1.png"; }; return 0; }
# The pause is for the app to take the new keyboard's keymap.
typed() { wtype -s 120 "$1"; sleep 0.1; }


if [ "${1:-}" != phone ]; then
echo "── the passcode ──"
"$root/bin/rime-computers" > "$W/qs.log" 2>&1 &
qs=$!
if until_ 20 is "s['vault'] == 'none' and s['pages'] == ['LockPage']"; then ok "it opens and asks for a passcode"; else bad "it did not open (state: $(state))"; tail -20 "$W/qs.log"; exit 1; fi
until_ 5 grep -q "touchscreen added" "$W/comp.log" || { bad "the compositor has no touchscreen"; exit 1; }
sleep 0.4; shot lock-first
press "Passcode, 8 or more characters"; typed "correct horse"; press "The same again"; typed "correct hors"; press "Set passcode"
never "two that differ set nothing" "v['do'] == 'create'"
typed "e"; press "Set passcode"
asked "the same twice sets it" "v['do'] == 'create' and v['passcode'] == 'correct horse'"
page "and the computers are there" ListPage; shot list

echo "── an approval ──"
asks() { printf '{"ev":"asks","computer":"k","approvals":[{"id":"%s","fingerprint":"%s","tool":"run_command","args":"%s","summary":"Tidy up","scopes":["process.exec"],"reasons":["Asks before it runs a command"],"deciding":null}],"requests":[],"grants":{},"system":[]}' "$@"; }
want "one is waiting" "s['waiting'] == 1"
read -r x y <<<"$(until_ 4 place "Allow once" >/dev/null; place "Allow once")"
fresh; say_ "$(asks a1 f2 "command: rm -rf build\\ncwd: /home/rime/rime-shell")"; sleep 0.15; t tap "$x" "$y"
never "one that changed under the finger is not answered" "v['do'] == 'approve'"
sleep 0.4; t tap "$x" "$y"
asked "then it is, as it reads now" "v['do'] == 'approve' and v['computer'] == 'k' and v['approval'] == 'a1' and v['fingerprint'] == 'f2'"
want "and it is gone" "s['waiting'] == 0"
fresh; say_ "$(asks a2 f3 "$(python3 -c 'print("\\n".join("line %d of a long script" % i for i in range(60)), end="")')")"; sleep 0.8; shot approval-long
[ -z "$(place "Allow once")" ] && ok "a long one cannot be allowed from its card" || bad "a long one offers Allow on its card"
press "Read all of it"; page "it opens on its own page" ApprovalPage; shot approval-page
for _ in 1 2 3; do swipe 216 700 216 120 150; sleep 0.3; done; sleep 0.8; shot approval-end
never "and is not allowed yet" "v['do'] in ('approve', 'deny')"
press "Don’t allow"; asked "read to its end, it is turned down" "v['do'] == 'deny' and v['approval'] == 'a2'"
wtype -s 120 -M alt -k Left -m alt; page "Alt+Left, the side swipe, goes back" ListPage

echo "── a computer ──"
fresh; press "katana, 2 agents, 1 waiting for you"
page "tapped, it opens" ComputerPage; shot computer
asked "and the helper knows which one is looked at" "v['do'] == 'near' and v['computer'] == 'k'"
press "Fix the lid sleep bug, working · Claude · rime-shell · 3 min"
page "an agent opens" SessionPage
asked "and its output is asked for" "v['do'] == 'watch' and v['id'] == 3 and v['started'] == 103"; sleep 0.3; shot session
fresh; press "Reply"; typed "yes, go on"; shot reply; press "Send"
asked "a reply goes to that session and no other" "v['do'] == 'reply' and v['id'] == 3 and v['started'] == 103 and v['text'] == 'yes, go on'"
press "What can be done to it"; sleep 0.3; shot session-menu; fresh; press "Stop this agent"
never "stopping it asks first" "v['do'] == 'signal'"
press "Tap again to stop it"; asked "and then does" "v['do'] == 'signal' and v['signal'] == 'term' and v['id'] == 3"

echo "── the terminal ──"
fresh; press "Open its terminal"; page "it opens" TermPage
asked "at the size of the screen" "v['do'] == 'term_open' and v['id'] == 3 and 40 <= v['cols'] <= 70 and 25 <= v['rows'] <= 60"; sleep 0.3
t tap 200 300; typed "ls -l"; shot terminal
asked "typing goes to it" "v['do'] == 'term_text' and v['text'] in ('l', 'ls', 'ls -l')"
fresh; wtype -s 120 -M ctrl c -m ctrl; asked "Ctrl+C is Ctrl+C" "v['do'] == 'term_text' and v['text'] == 'c' and v['mods'] == 4"
fresh; wtype -s 120 -k Escape; asked "Escape goes to it too" "v['do'] == 'term_key' and v['key'] == 'escape'"
fresh; t drag 200 300 200 500 200 "then" up; asked "a drag down goes back through it" "v['do'] == 'term_scroll' and v['lines'] > 0"
sleep 0.5; shot terminal-back; fresh; press "Larger text"; asked "larger text is fewer columns" "v['do'] == 'term_size'"
fresh; press "Back"; page "back" SessionPage; asked "closes it" "v['do'] == 'term_close'"
press "Back"; page "and back" ComputerPage

echo "── start an agent ──"
fresh; press "Start an agent"; page "it asks what, where and who" StartPage; press "notes, /home/rime/notes"; press "Codex"
press "What should it do?"; typed "Sort them"; sleep 0.2; shot start; press "Start"
asked "and starts that" "v['do'] == 'start' and v['project'] == '/home/rime/notes' and v['agent'] == 'codex' and v['prompt'] == 'Sort them' and v['checkpoint']"
page "its page opens in the place of the form" SessionPage
want "with the computer beneath" "s['pages'] == ['ListPage', 'ComputerPage', 'SessionPage']"
press "Back"; page "back" ComputerPage

echo "── the touchpad ──"
fresh; press "Use this phone as its touchpad"; page "it opens" PadPage; sleep 0.3; shot pad-off
press "Try again"; asked "off, it says how to turn it on, and tries again" "v['do'] == 'pad_retry'"; sleep 0.3; shot pad
fresh; swipe 150 250 250 330 200
asked "a finger lands" "v['do'] == 'pad_down' and 140 < v['x'] < 150 or v['do'] == 'pad_down'"
asked "moves" "v['do'] == 'pad_move'"; asked "and lifts" "v['do'] == 'pad_up'"
fresh; t two 150 250 250 250; asked "two fingers are two" "v['do'] == 'pad_down' and v['finger'] != 0"
read -r x y <<<"$(place "Left button")"; fresh; hold "$x" "$y" 300
asked "a button is held" "v['do'] == 'pad_button' and v['button'] == 'left' and v['down']"
asked "and let go" "v['do'] == 'pad_button' and v['button'] == 'left' and not v['down']"
press "Ctrl"; asked "Ctrl waits for the next key" "v['do'] == 'pad_mod' and v['mod'] == 'ctrl'"
fresh; press "Back"; page "back" ComputerPage; asked "lets go of the computer" "v['do'] == 'pad_close'"

echo "── the rest ──"
press "More about this computer"; page "what its agents may always do" AccessPage; sleep 0.3; shot access
fresh; press "Bash(git status), /home/rime/rime-shell"; asked "can be taken back" "v['do'] == 'revoke' and v['key'] == 'Bash(git status)'"
fresh; press "Remove from this phone"; never "removing it asks first" "v['do'] == 'forget'"
press "Back"; press "Back"; page "the first page" ListPage
press "Settings"; page "settings" SettingsPage; sleep 0.3; shot settings
fresh; press "Lock now"; asked "locks" "v['do'] == 'lock'"; page "and only the passcode is left" LockPage; shot locked
press "Passcode"; typed "not this one"; press "Unlock"; sleep 0.4; shot wrong; want "a wrong one opens nothing" "s['vault'] == 'locked'"
press "Passcode"; typed "correct horse"; press "Unlock"; page "the right one does" ListPage
press "Pair a computer"; page "pairing" PairPage; sleep 0.3; shot pair
press "Pairing code"; typed "apex-remote:x"; press "Pair"; asked "the line goes to the helper" "v['do'] == 'pair' and v['code'] == 'apex-remote:x'"
page "paired, it offers the second code" JoinPage; want "in the place of the first" "s['pages'] == ['ListPage', 'JoinPage']"
fresh; press "Six digits"; typed "12345"; wtype -s 120 -k Return; never "five digits are not sent" "v['do'] == 'join'"
typed "7"; sleep 0.2; shot join; press "Pair"; asked "six are" "v['do'] == 'join' and v['computer'] == 'k' and v['code'] == '123457'"
sleep 0.4; shot join-wrong; page "a wrong one stays, to try a new one" JoinPage
press "Not now"; page "and can wait" ListPage; share="Share with katana, Earbuds, copies and files between the two"
press "katana, 2 agents, 1 waiting for you"; press "More about this computer"; asked "its page asks if it is one already" "v['do'] == 'look_here'"
press "$share"; page "and offers it again" JoinPage
press "Six digits"; typed "123 456"; press "Pair"; page "the right one is done" AccessPage
sleep 0.4; [ -z "$(place "$share")" ] && ok "and is not offered any more" || bad "still offered once paired"
press "Back"; press "Back"; page "the first page again" ListPage

echo "── the log ──"
if grep -E "TypeError|ReferenceError|is not a type|Binding loop|Unable to assign|Cannot (read|assign|call)|src/apps/.*(WARN|rror)" "$W/qs.log"; then bad "QML complaints (above)"; else ok "no QML complaint in the whole run"; fi
if grep -F "correct horse" "$W/qs.log"; then bad "the passcode is in the app's log"; else ok "the passcode is not in the app's log"; fi
[ -z "$(headless_privileged_calls)" ] && ok "no privilege helper was called" || bad "privileged calls: $(headless_privileged_calls)"
fi

if [ "${1:-}" != alone ]; then
echo "── in the phone's shell ──"
# The whole phone: the shell, its keyboard, and the app started from its icon.
# Positions here are the panel's own pixels.
[ -n "$qs" ] && { kill "$qs" 2>/dev/null; wait "$qs" 2>/dev/null; }
"$rr" --output HEADLESS-1 --custom-mode 1080x2400 --scale 2.5
export XDG_DATA_DIRS="$W/none"
# "3 min" is on the row pressed below, and the first part can take a minute.
FAKE_LINK_NOW="$(($(date +%s) * 1000))"; export FAKE_LINK_NOW
mkdir -p "$XDG_DATA_HOME/applications"
# The log says what the app draws: every frame ends in a wl_surface.commit.
printf '#!/bin/sh\nWAYLAND_DEBUG=1 exec "%s" > "%s" 2>&1\n' "$root/bin/rime-computers" "$W/wayland.log" > "$W/bin/computers-traced"; chmod +x "$W/bin/computers-traced"
sed "s|^Exec=.*|Exec=$W/bin/computers-traced|; /^Icon=/d" "$root/dots-extra/computers-app/org.rimeos.Computers.desktop" > "$XDG_DATA_HOME/applications/org.rimeos.Computers.desktop"
"$root/bin/rime-shell-mobile" > "$W/shell.log" 2>&1 & qs=$!
p() { python3 "$here/lib/vtouch.py" "$W/touch" 1080x2400 "$@"; }
phone() { "$root/bin/rime-shell-mobile" ipc call mobile status 2>/dev/null | python3 -c 'import json,sys
try: s = json.load(sys.stdin)
except ValueError: sys.exit(1)
sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
# still <what>: no frame in two seconds in which nothing happens. One is let by
# for a "3 min" that turns 4.
frames() { grep -cE 'wl_surface#[0-9]+\.commit' "$W/wayland.log"; }
still() { local a b; sleep 1; a=$(frames); sleep 2; b=$(frames)
    if [ "$a" -gt 10 ] && [ $((b - a)) -le 1 ]; then ok "$1"; else bad "$1: $((b - a)) frames in two seconds, after $a"; fi; }
until_ 20 phone "s['ready'] and s['keyboardReady']" || bad "the phone's shell did not start: $(tail -5 "$W/shell.log")"
sleep 0.7; shot home; p tap 194 2077
if until_ 15 phone "s['view'] == 'app' and s['apps'] == ['org.rimeos.Computers'] and not s['moving']"; then ok "its icon opens it, under its own name"; else bad "the icon (the shell: $("$root/bin/rime-shell-mobile" ipc call mobile status 2>/dev/null))"; fi
want "asking for the passcode, with the keyboard up and room made for it" "s['width'] == 432 and 600 < s['height'] < 700"
# Down by the status bar: the app's own units, on the panel.
press() {
    local at x y
    until_ 4 place "$1" >/dev/null || { bad "there is nothing to press called \"$1\" (state: $(state))"; echo "run-computers-app-test: stopped, passed=$pass failed=$fail"; exit 1; }
    at="$(place "$1")"; read -r x y <<<"$at"
    p tap $((x * 5 / 2)) $(((y + 40) * 5 / 2)); sleep 0.1; }
# key <label or kind> [control]: that key of the shell's own keyboard
key() { local at; at="$(node -e '
const L = require(process.argv[1] + "/src/mobile/osklayout.js"), S = 2.5, px = v => Math.round(v * 1080 / S / 411) * S;
const [want, purpose, control] = process.argv.slice(2), rows = control ? 5 : 4;
const width = 1080 - 2 * px(3), height = rows * px(52), keys = L.place("letters", purpose, !!control, width, height);
const key = keys.find(k => k.label === want) || keys.find(k => k.kind === want);
const top = 2400 - px(28) - (rows * px(52) + px(8) + px(6)) + px(4);
console.log(Math.round(px(3) + key.x + key.width / 2), Math.round(top + key.y + key.height / 2));' "$root" "$1" "${3:-text}" "${2:-}")"
    # shellcheck disable=SC2086  # two words
    p tap $at; sleep 0.05; }
press "Passcode, 8 or more characters"
until_ 4 phone "s['keyboard']" && ok "a field brings the phone's keyboard" || bad "no keyboard"; sleep 0.4; shot phone-passcode
for c in p a s s w o r d; do key "$c"; done; press "The same again"; sleep 0.2; for c in p a s s w o r d; do key "$c"; done
fresh; mark=0; press "Set passcode"; asked "which types into it" "v['do'] == 'create' and v['passcode'] == 'password'"
page "and it opens" ListPage
until_ 4 phone "not s['keyboard']" && ok "and the keyboard goes" || bad "the keyboard stayed (state: $(state))"; shot phone-list
still "the list draws nothing while nothing changes"
fresh; p swipe 5 1200 400 1200 150; sleep 0.4; want "back from the side, on the first page, stays" "s['pages'] == ['ListPage']"
press "katana, 2 agents, 2 waiting for you"; page "a computer" ComputerPage
p swipe 5 1200 400 1200 150; page "and back with a swipe from the side" ListPage
press "katana, 2 agents, 2 waiting for you"; page "the computer" ComputerPage
press "Fix the lid sleep bug, working · Claude · rime-shell · 3 min"; page "an agent" SessionPage
press "Open its terminal"; page "a terminal" TermPage
p tap 540 900; until_ 4 phone "s['keyboard']" && ok "a tap on it brings the keyboard" || bad "no keyboard for the terminal"; sleep 0.5
asked "and it is resized to what is left" "v['do'] == 'term_size' and v['rows'] < 32"
still "nor does a terminal, cursor and all"
fresh; key l 1; key s 1; asked "which types into it" "v['do'] == 'term_text' and v['text'].startswith('l')"
key enter 1; asked "Enter" "v['do'] == 'term_key' and v['key'] == 'enter' or v['do'] == 'term_text' and v['text'] in ('\\n', '\\r')"
key Esc 1; asked "Esc, from its row of keys" "v['do'] == 'term_key' and v['key'] == 'escape'"
key Ctrl 1; key c 1; asked "Ctrl and C" "v['do'] == 'term_text' and v['text'] == 'c' and v['mods'] == 4"; shot phone-terminal
fresh; p swipe 540 2385 540 1300 120; until_ 5 phone "s['view'] == 'home'" && ok "the pill goes home" || bad "not home"
asked "and the helper is told nobody is looking" "v['do'] == 'visible' and not v['on']"
fi

echo
echo "run-computers-app-test: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
