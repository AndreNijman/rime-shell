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
#  PALETTE=light is the phone by day. SHOTS=<dir> keeps a picture of every screen. RIME_TOUCH_SHIM as in
#  run-mobile-shell-test.sh.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 wtype node

app=rime-computers target=computers suite=run-computers-app-test
# shellcheck source=tests/lib/phone-app.sh
. "$here/lib/phone-app.sh"
phone_app_begin

headless_rime_palette "${PALETTE:-dark}"
# The phone's own picture, and with it the colours a new phone has.
mkdir -p "$HOME/.config/rime-shell/src/user_data"
printf '{"currentWall":"%s"}\n' "$root/src/mobile/wallpaper.jpg" > "$HOME/.config/rime-shell/src/user_data/wallpaper.json"
export LC_ALL=C.UTF-8 RIME_SHELL_DIR="$root"
export FAKE_LINK_LOG="$W/asked" FAKE_LINK_SAY="$W/say"
FAKE_LINK_NOW="$(date +%s%3N)"; export FAKE_LINK_NOW
export RIME_COMPUTERS_LINK="${RIME_COMPUTERS_LINK:-$here/computers-link-fake.py}"
: > "$W/asked"

phone_app_start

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

echo "── none, and one that is away ──"
computers() { printf '{"ev":"state","vault":"open","computers":[%s],"pairing":false,"joining":false}' "$1"; }
away='{"id":"k","name":"katana","phase":"waiting","detail":"It did not answer on the home network or through the relay.","relay":false,"known":true,"live":2,"needs":0,"can":{"approve":true,"touchpad":true,"rename":true,"tail":true,"lock":true},"status":{},"joined":null}'
say_ "$(computers "")"; sleep 0.3; shot list-none
press "Pair a computer"; page "with no computer there is one thing to do" PairPage; press "Back"
say_ "$(computers "$away")"; press "katana, Can’t reach it. Trying again"; page "one out of reach still opens" ComputerPage; sleep 0.3; shot computer-away
[ -z "$(place "Terminal")$(place "Touchpad")$(place "Allow once")" ] && ok "and offers nothing it cannot do" || bad "it offers what it cannot do"
fresh; press "Try now"; asked "it can be tried at once" "v['do'] == 'retry' and v['computer'] == 'k'"
press "Back"; page "back" ListPage; say_ "$(computers "${away/waiting/up}")"

echo "── an approval ──"
asks() { printf '{"ev":"asks","computer":"k","approvals":[{"id":"%s","fingerprint":"%s","tool":"run_command","args":"%s","summary":"Tidy up","scopes":["process.exec"],"reasons":["Asks before it runs a command"],"deciding":null}],"requests":[],"grants":{},"system":[]}' "$@"; }
want "one is waiting" "s['waiting'] == 1"
read -r x y <<<"$(until_ 4 place "Allow once" >/dev/null; place "Allow once")"
fresh; say_ "$(asks a1 f2 "command: rm -rf build\\ncwd: /home/rime/rime-shell")"; sleep 0.15; t tap "$x" "$y"
never "one that changed under the finger is not answered" "v['do'] == 'approve'"
sleep 0.4; t tap "$x" "$y"
asked "then it is, as it reads now" "v['do'] == 'approve' and v['computer'] == 'k' and v['approval'] == 'a1' and v['fingerprint'] == 'f2'"
want "and it is gone" "s['waiting'] == 0"
two() { python3 -c 'import json
print(json.dumps({"ev": "asks", "computer": "k", "requests": [], "grants": {}, "system": [], "approvals": [
    {"id": i, "fingerprint": "f" + i, "tool": "run_command", "args": "command: make " + i, "summary": None, "scopes": [], "reasons": [], "deciding": None} for i in ("b1", "b2")]}))'; }
say_ "$(two)"; want "two wait" "s['waiting'] == 2"; sleep 1.2; shot approval-two
read -r x y <<<"$(place "Allow once")"
fresh; t tap "$x" "$y"; asked "the first is answered" "v['do'] == 'approve' and v['approval'] == 'b1'"
for _ in 1 2 3 4; do t tap "$x" "$y"; sleep 0.08; done
never "and a finger still tapping does not answer the one that moves up under it" "v['do'] == 'approve' and v['approval'] == 'b2'"
sleep 1; t tap "$x" "$y"; asked "until it has stood still" "v['do'] == 'approve' and v['approval'] == 'b2' and v['fingerprint'] == 'fb2'"
want "and both are gone" "s['waiting'] == 0"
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
press "Fix the lid sleep bug, Working, quiet for 3 min"
page "an agent opens" SessionPage
asked "and its output is asked for" "v['do'] == 'watch' and v['id'] == 3 and v['started'] == 103"; sleep 0.3; shot session
fresh; press "Reply"; typed "yes, go on"; sleep 0.2; shot reply; press "Send"
asked "a reply goes to that session and no other" "v['do'] == 'reply' and v['id'] == 3 and v['started'] == 103 and v['text'] == 'yes, go on'"
want "and is on the page as it was sent" "s['sent'] == 1"; shot sent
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

fresh; press "Terminal, Fix the lid sleep bug"; page "the computer's own row opens it as well" TermPage; asked "the agent that did something last" "v['do'] == 'term_open' and v['id'] == 3"
press "Back"; page "back" ComputerPage

echo "── start an agent ──"
fresh; press "Start an agent"; page "it asks what, where and who" StartPage; press "notes, /home/rime/notes"; press "Codex"
press "What should it do?"; typed "Sort them"; sleep 0.2; shot start; press "Start"
asked "and starts that" "v['do'] == 'start' and v['project'] == '/home/rime/notes' and v['agent'] == 'codex' and v['prompt'] == 'Sort them' and v['checkpoint']"
page "its page opens in the place of the form" SessionPage
want "with the computer beneath" "s['pages'] == ['ListPage', 'ComputerPage', 'SessionPage']"
press "Back"; page "back" ComputerPage

echo "── the touchpad ──"
fresh; press "Touchpad"; page "it opens" PadPage; sleep 0.3; shot pad-off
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
press "Manage katana"; page "what its agents may always do" AccessPage; sleep 0.3; shot access
fresh; press "Take back Bash(git status)"; asked "can be taken back" "v['do'] == 'revoke' and v['key'] == 'Bash(git status)'"
fresh; press "Remove from this phone"; never "removing it asks first" "v['do'] == 'forget'"
press "Back"; press "Back"; page "the first page" ListPage
press "Settings"; page "settings" SettingsPage; sleep 0.3; shot settings
fresh; press "Lock now"; asked "locks" "v['do'] == 'lock'"; page "and only the passcode is left" LockPage; shot locked
press "Passcode"; typed "not this one"; press "Unlock"; sleep 0.4; shot wrong; want "a wrong one opens nothing" "s['vault'] == 'locked'"
press "Passcode"; typed "correct horse"; press "Unlock"; page "the right one does" ListPage
press "Pair a computer"; page "pairing" PairPage; sleep 0.3; shot pair
press "Pairing code"; typed "apex-remote:x"; sleep 0.5; shot pair-code; press "Pair"; asked "the line goes to the helper" "v['do'] == 'pair' and v['code'] == 'apex-remote:x'"
page "paired, it offers the second code" JoinPage; want "in the place of the first" "s['pages'] == ['ListPage', 'JoinPage']"
fresh; press "Six digits"; typed "12345"; wtype -s 120 -k Return; never "five digits are not sent" "v['do'] == 'join'"
typed "7"; sleep 0.2; shot join; press "Pair"; asked "six are" "v['do'] == 'join' and v['computer'] == 'k' and v['code'] == '123457'"
sleep 0.4; shot join-wrong; page "a wrong one stays, to try a new one" JoinPage
press "Not now"; page "and can wait" ListPage; share="Share with katana, Earbuds, copies and files between the two"
press "katana, 2 agents, 1 waiting for you"; press "Manage katana"; asked "its page asks if it is one already" "v['do'] == 'look_here'"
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
# "3 min" is on the row pressed below, and the first part can take a minute.
FAKE_LINK_NOW="$(($(date +%s) * 1000))"; export FAKE_LINK_NOW
phone_shell_start "$root/dots-extra/computers-app/org.rimeos.Computers.desktop"
shot home; p tap 139 2057
if until_ 15 phone "s['view'] == 'app' and s['apps'] == ['org.rimeos.Computers'] and not s['moving']"; then ok "its icon opens it, under its own name"; else bad "the icon (the shell: $("$root/bin/rime-shell-mobile" ipc call mobile status 2>/dev/null))"; fi
want "asking for the passcode, with the keyboard up and room made for it" "s['width'] == 432 and 600 < s['height'] < 700"
press() { phone_press "$1"; }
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
p swipe 540 1800 540 700 150; sleep 0.6
press "Fix the lid sleep bug, Working, quiet for 3 min"; page "an agent" SessionPage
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

phone_app_end
