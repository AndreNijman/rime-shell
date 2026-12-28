#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-mobile-shell-test.sh — the phone shell, driven by a finger and nothing
#  else (shell-mobile.qml, src/mobile/).
#
#  The whole shell under a headless labwc at 1080x2400, on the labwc
#  configuration the phone ships (dots-extra/mobile/labwc). Every step below is
#  a touch: tests/mobile-touch-shim.c gives the compositor a touchscreen, so an
#  event goes panel -> seat -> wl_touch -> client, and there is no pointer and
#  no key press anywhere in the run. The exceptions are named: the power key,
#  which a phone has, and a notification, which an app sends.
#
#  What is asserted is what the other side saw: the size an app was given, the
#  text that arrived in its field, the password PAM was handed, the processes
#  still running. The shell's own account (`mobile status`) is used to wait and
#  to say where it thinks it is.
#
#    * home, the drawer, its search, opening an app, and an app that never opens
#    * an app gets the space between the two strips, and all of it back when the
#      keyboard goes; with an app in front the full-screen layer is unmapped
#    * the pill: home, the switcher, the app before; cards thrown away and
#      tapped; close all
#    * the keyboard: two fingers at once, shift, accents, symbols, Enter,
#      backspace, Ctrl; it opens and closes with a text field
#    * the shade: from home and over an app, a tile, a notification's tap
#    * the lock: a wrong PIN, the letters, the wait after five wrong ones, that
#      a right PIN is not even asked about during it, that nothing typed on the
#      lock reaches an app, and that the power key locks
#    * the same phone at compositor scale 2
#
#  SHOTS=<dir> keeps a picture of every screen.
#  RIME_TOUCH_SHIM=<.so> uses a shim already built; otherwise it is compiled
#  here, which needs the headers of the wlroots labwc was built with.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 node

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

real_labwc="$(command -v labwc)"
headless_begin
W="$HEADLESS_W"
qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM

# ── a touchscreen ────────────────────────────────────────────────────────────
shim="${RIME_TOUCH_SHIM:-}"
if [ -z "$shim" ]; then
    wl="$(pkg-config --list-all 2>/dev/null | awk '/^wlroots-0/ {print $1; exit}')"
    [ -n "$wl" ] && command -v "${CC:-cc}" >/dev/null || { echo "SKIP: no compiler and wlroots headers to build the touchscreen with"; exit 0; }
    shim="$W/touch-shim.so"
    # shellcheck disable=SC2046  # pkg-config's answer is words
    "${CC:-cc}" -shared -fPIC -O1 -DWLR_USE_UNSTABLE -o "$shim" "$here/mobile-touch-shim.c" \
        $(pkg-config --cflags --libs "$wl" wayland-server pixman-1) -ldl || { echo "FAIL: the touch shim did not compile"; exit 1; }
fi
mkfifo "$W/touch"
# The phone's own labwc files, less autostart: the shell is started below.
mkdir "$W/labwc"
cp "$root/dots-extra/mobile/labwc/rc.xml" "$root/dots-extra/mobile/labwc/environment" "$W/labwc/"
export RIME_TOUCH_FIFO="$W/touch"
cat > "$W/bin/labwc" <<LAB
#!/bin/sh
export LD_PRELOAD="$shim"
exec "$real_labwc" -C "$W/labwc" "\$@"
LAB
chmod +x "$W/bin/labwc"

# ── the shell under test: this tree, with a private PAM directory ────────────
tree="$W/tree"; mkdir -p "$tree/pam.d"
cp -r "$root/src" "$root/shell-mobile.qml" "$root/bin" "$tree/"
cat > "$tree/pam.d/check-pw" <<CHECK
#!/bin/sh
pw="\$(head -c 512 | tr -d '\\000\\n')"
printf '%s\\n' "\$pw" >> "$tree/pam.d/received"
[ "\$pw" = 2580 ] || [ "\$pw" = "pass Word1" ]
CHECK
chmod +x "$tree/pam.d/check-pw"
: > "$tree/pam.d/received"
printf 'auth required pam_exec.so expose_authtok quiet %s\naccount required pam_permit.so\n' "$tree/pam.d/check-pw" > "$tree/pam.d/system-auth"
python3 - "$tree/src/mobile/MobileLock.qml" "$tree/pam.d" <<'PY' || exit 1
import sys
p, d = sys.argv[1:3]
s = open(p).read()
old = 'config: "system-auth"\n'
if s.count(old) != 1: sys.exit("the PamContext's config line is not where it was")
open(p, "w").write(s.replace(old, old + '            configDirectory: "%s"\n' % d, 1))
PY
export RIME_SHELL_DIR="$tree"
ln -s "$tree/bin/rime-shell-mobile" "$W/bin/rime-shell-mobile"

# ── the apps ─────────────────────────────────────────────────────────────────
export XDG_DATA_DIRS="$W/none" LC_ALL=C.UTF-8
apps="$XDG_DATA_HOME/applications"; mkdir -p "$apps"
for a in Alpha Beta Gamma; do
    printf '#!/bin/sh\nPROBE_NAME=%s QS_APP_ID=%s exec quickshell -p "%s/mobile-probe-app.qml" >> "%s/%s.log" 2>&1\n' "$a" "$a" "$here" "$W" "$a" > "$W/bin/$a"
    chmod +x "$W/bin/$a"; : > "$W/$a.log"
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n' "$a" "$W/bin/$a" > "$apps/$a.desktop"
done
printf '[Desktop Entry]\nType=Application\nName=Never\nExec=true\n' > "$apps/Never.desktop"

headless_rime_palette dark
printf '{"currentWall":"%s","mode":"dark"}' "$HEADLESS_WALLPAPER" > "$HOME/.config/rime-shell/src/user_data/wallpaper.json"

headless_start labwc 1080x2400 || exit 0
rr="$(headless_real_wlr_randr)"

# ── talking to it ────────────────────────────────────────────────────────────
t()    { python3 "$here/lib/vtouch.py" "$W/touch" 1080x2400 "$@"; }
call() { rime-shell-mobile ipc call "$@" 2>/dev/null; }
state() { call mobile status; }
# is <python expression over s>: true of the shell's state now
is() { state | python3 -c 'import json,sys
try: s = json.load(sys.stdin)
except ValueError: sys.exit(1)
sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
# until_ <seconds> <command...>
until_() {
    local end=$(( $(date +%s%N) + $1 * 1000000000 )); shift
    until "$@"; do [ "$(date +%s%N)" -lt "$end" ] || return 1; sleep 0.05; done
}
# want <label> <expression>: it becomes true, and nothing is still moving
want() { if until_ 5 is "not s['moving'] and ($2)"; then ok "$1"; else bad "$1 (state: $(state))"; fi; }
# said <app> <json text>: the app wrote it down (since `mark`)
declare -A at=([Alpha]=0 [Beta]=0 [Gamma]=0)
mark() { at[$1]=$(stat -c %s "$W/$1.log"); }
said() { tail -c +$(( ${at[$1]} + 1 )) "$W/$1.log" | grep -qF "PROBE $1 $2"; }
heard() { if until_ 4 said "$2" "$3"; then ok "$1"; else bad "$1 (wanted $3; $(tail -c +$(( ${at[$2]} + 1 )) "$W/$2.log" | grep PROBE | tail -3 | tr '\n' ' '))"; fi; }
shot() { [ -n "${SHOTS:-}" ] && command -v grim >/dev/null && { mkdir -p "$SHOTS"; sleep 0.15; PATH="${PATH#"$W/bin:"}" grim "$SHOTS/$1.png"; }; return 0; }

# Sizes in the shell's own unit, 1/411 of the width, whatever the scale.
u() { python3 -c 'import sys; print(*(round(float(v) * 1080 / 411) for v in sys.argv[1:]))' "$@"; }
read -r BAR NAV <<<"$(u 40 28)"
# k <key> [page] [purpose] [control]: where that key is, asked of the shell's own layout
k() { node -e '
const L = require(process.argv[1] + "/src/mobile/osklayout.js"), U = 1080 / 411, px = v => Math.round(v * U);
const [want, page = "letters", purpose = "text", control = ""] = process.argv.slice(2), rows = control ? 5 : 4;
const width = 1080 - 2 * px(3), height = rows * px(52), keys = L.place(page, purpose, !!control, width, height);
const key = keys.find(k => k.label === want) || keys.find(k => k.kind === want);
const top = 2400 - px(28) - (rows * px(52) + px(8) + px(6)) + px(4);
console.log(Math.round(px(3) + key.x + key.width / 2), Math.round(top + key.y + key.height / 2));' "$root" "$@"; }
key() { local x y; read -r x y <<<"$(k "$@")"; t tap "$x" "$y"; sleep 0.04; }
typed() { local i; for ((i = 0; i < ${#1}; i++)); do key "${1:i:1}"; done; }
# pin <digits>: on the lock's pad ("<" backspace, ">" enter)
pin() { local i args=() c n x y w=205 g=53 r=237
    for ((i = 0; i < ${#1}; i++)); do
        c="${1:i:1}"; case "$c" in 0) n=10 ;; "<") n=9 ;; ">") n=11 ;; *) n=$((c - 1)) ;; esac
        x=$(( 180 + w / 2 + (n % 3) * (w + g) )); y=$(( 1247 + w / 2 + (n / 3) * r ))
        args+=(tap "$x" "$y" "then" wait 60 "then")
    done
    t "${args[@]}" wait 1; }
EDGE=2385
home_()     { t swipe 540 $EDGE 540 1300 120; }
switcher_() { t swipe 540 $EDGE 540 1650 350 200; }
# The home grid: four across, one row of tiles above the search field.
tile() { t tap $(( 170 + 247 * $1 )) 1955; }

echo "── start ──"
rime-shell-mobile > "$W/qs.log" 2>&1 &
qs=$!
if until_ 20 is "s['ready'] and s['keyboardReady']"; then ok "the shell says it is ready, with its keyboard"; else bad "not ready after 20 s"; tail -20 "$W/qs.log"; exit 1; fi
until_ 5 grep -q "touchscreen added" "$W/comp.log" || { bad "the compositor has no touchscreen"; exit 1; }
sleep 0.7; shot home
full="$((2400 - BAR - NAV))"

echo "── an app ──"
mark Alpha; tile 0
want "a tap on its icon opens the app" "s['view'] == 'app' and s['apps'] == ['Alpha']"
heard "it is given the space between the strips" Alpha "{\"size\":[1080,$full]}"
want "the full-screen layer is unmapped behind it" "not s['stage']"
t tap 500 1000
heard "a touch reaches it, where it was" Alpha "{\"touch\":[500,$((1000 - BAR))]}"
shot app

echo "── the keyboard ──"
mark Alpha; t tap 500 $((BAR + 270))
want "a text field brings the keyboard" "s['keyboard']"
kb="$(( $(u 52) * 4 + $(u 8) + $(u 6) ))"
heard "and the app makes room for it" Alpha "{\"size\":[1080,$((full - kb))]}"
typed "hey"
heard "taps type" Alpha '{"text":"hey"}'
# shellcheck disable=SC2046
t two $(k t) $(k o)
heard "a second finger landing before the first lifts loses neither" Alpha '{"text":"heyto"}'
key shift; key q; key u
heard "shift is for one letter" Alpha '{"text":"heytoQu"}'
key shift; key shift; key a; key b; key shift; key c
heard "twice, it stays until it is tapped again" Alpha '{"text":"heytoQuABc"}'
# shellcheck disable=SC2046
t hold $(k e) 650
heard "a held key gives its accent" Alpha '{"text":"heytoQuABcè"}'
key page; shot symbols; key 7 symbols; key "@" symbols; key page symbols
heard "the symbols page types" Alpha '{"text":"heytoQuABcè7@"}'
# shellcheck disable=SC2046
t hold $(k backspace) 900; sleep 0.3
if until_ 2 said Alpha '{"text":"heytoQuABcè7"}' && said Alpha '{"text":"heytoQ"}'; then ok "backspace held keeps going"; else bad "backspace held"; fi
key enter
if until_ 3 said Alpha '{"enter":'; then ok "Enter reaches the app"; else bad "Enter did not reach the app"; fi
shot keyboard
mark Alpha; t tap 965 $((2400 - NAV / 2))
want "its button puts it away" "not s['keyboard']"
heard "and the app has the room back" Alpha "{\"size\":[1080,$full]}"
t tap 965 $((2400 - NAV / 2)); want "and brings it back" "s['keyboard']"

echo "── the pill ──"
switcher_; want "up and stop: the switcher" "s['view'] == 'switcher' and not s['keyboard']"; shot switcher
t tap 540 1100; want "a tap on the card: the app again" "s['view'] == 'app' and not s['stage']"
home_; want "a flick up: home" "s['view'] == 'home'"
mark Beta; tile 1; want "a second app" "s['view'] == 'app' and s['apps'] == ['Beta', 'Alpha']"
heard "is drawn at full size" Beta "{\"size\":[1080,$full]}"
mark Alpha; t swipe 400 $EDGE 900 $EDGE 150
want "right along the strip: the app before" "s['view'] == 'app' and s['apps'] == ['Alpha', 'Beta']"
t tap 600 1200; heard "which is the one touched now" Alpha '{"touch":[600,'
t swipe 540 $EDGE 540 2330 300 200; want "a small pull lets go of nothing" "s['view'] == 'app' and s['apps'][0] == 'Alpha'"
tap_strip() { t tap 540 $EDGE; }; tap_strip; want "a tap on the strip is not a gesture" "s['view'] == 'app' and not s['stage']"
home_; want "home" "s['view'] == 'home'"
tile 2; want "a third app" "s['apps'] == ['Gamma', 'Alpha', 'Beta']"
switcher_; want "three cards" "s['view'] == 'switcher'"; shot switcher3
t swipe 300 1100 800 1100 250; want "sideways moves through them" "s['index'] == 1"
t swipe 540 1100 540 300 150
if until_ 5 is "s['apps'] == ['Gamma', 'Beta']" && ! pgrep -f "PROBE_NAME=Alpha|$W/bin/Alpha" >/dev/null; then ok "a card thrown up closes its app"; else bad "the card thrown up (state: $(state))"; fi
want "and the switcher stays" "s['view'] == 'switcher'"
t tap 540 $((2400 - NAV - $(u 28) - $(u 24))); want "Close all closes them, and that is home" "s['view'] == 'home' and s['apps'] == []"

echo "── the drawer ──"
t swipe 540 1300 540 600 180; want "up from home: every app" "s['drawer'] == 1"; shot drawer
t swipe 540 900 540 1700 200; want "pulled down, it goes" "s['drawer'] == 0"
t tap 540 $((2400 - NAV - $(u 18) - $(u 26))); want "Search opens it with the keyboard" "s['drawer'] == 1 and s['keyboard']"
typed "bet"; sleep 0.3; shot search
mark Beta; key enter; want "typing finds an app, Enter opens it" "s['view'] == 'app' and s['apps'] == ['Beta'] and s['drawer'] == 0"
home_; want "home again" "s['view'] == 'home'"
t hold 911 1955 700; want "a held icon offers more" "s['sheet'] == 'app'"; shot appsheet
t tap 400 600; want "a tap outside puts that away" "s['sheet'] == ''"
tile 3; want "an app with no window shows its card" "s['launching']"
sleep 4.2; t tap 540 $((2400 - NAV - $(u 28) - $(u 24))); want "which can be cancelled" "not s['launching'] and s['view'] == 'home'"

echo "── the shade ──"
t swipe 540 900 540 1700 200; want "down from home: quick settings" "s['shade'] == 1"; shot shade
t swipe 540 $EDGE 540 1700 150; want "the pill closes it" "s['shade'] == 0 and s['view'] == 'home'"
tile 1; want "an app in front" "s['view'] == 'app'"
t swipe 300 20 300 1200 200; want "down from the status bar, over the app" "s['shade'] == 1 and s['view'] == 'app'"
t tap 780 565; want "a tile is a switch" "s['dnd']"
t tap 780 565; want "both ways" "not s['dnd']"
t swipe 540 2280 540 1200 200; want "its lower edge pushes it up, and the app is there" "s['shade'] == 0 and s['view'] == 'app' and not s['stage']"
home_; want "home" "s['view'] == 'home'"
if command -v gdbus >/dev/null; then
    gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications \
        --method org.freedesktop.Notifications.Notify "Beta" 0 "" "Hello" "From an app" "[]" "{}" 8000 >/dev/null 2>&1
    want "a notification arrives" "s['notifications'] == 1"; sleep 0.4; shot toast
    t tap 540 $((BAR + 90)); want "tapped, it opens its app" "s['view'] == 'app' and s['notifications'] == 0"
    home_; want "home" "s['view'] == 'home'"
else echo "  SKIP  notifications: no gdbus"; fi

echo "── the lock ──"
received() { cat "$tree/pam.d/received"; }
tile 1; want "an app, with its field" "s['view'] == 'app'"; t tap 500 $((BAR + 270)); want "being typed in" "s['keyboard']"
t swipe 300 20 300 1200 200; want "the shade" "s['shade'] == 1"
t tap 965 $((BAR + $(u 32))); want "the power button's sheet" "s['sheet'] == 'power'"; shot power
rows=$((2400 - NAV - $(u 16) - $(u 58) * 5 / 2 - $(u 8)))
mark Beta; t tap 400 "$rows"; want "Lock locks" "s['locked'] and s['secure']"; sleep 0.3; shot lock
t swipe 540 $EDGE 540 1300 120; t swipe 540 20 540 1200 150; sleep 0.3
want "no gesture leaves it" "s['locked'] and s['secure'] and s['shade'] == 0"
pin "1234>"; until_ 3 eval '[ "$(received)" = 1234 ]' && ok "a PIN is handed to PAM as typed" || bad "PAM got: $(received)"
sleep 0.3; shot wrongpin; want "a wrong one stays locked" "s['locked'] and s['secure']"
pin "2599<<80>"; want "the right one, corrected on the way, unlocks" "not s['locked'] and not s['secure']"
[ "$(received | tail -1)" = 2580 ] && ok "and PAM saw it corrected" || bad "PAM got: $(received | tail -1)"
want "back in the app that was open" "s['view'] == 'app' and s['apps'][0] == 'Beta'"
if tail -c +$(( ${at[Beta]} + 1 )) "$W/Beta.log" | grep -q 'PROBE Beta {"text"'; then bad "what was typed on the lock reached an app"; else ok "nothing typed on the lock reached the app"; fi

call mobile power; want "the power key locks" "s['locked'] and s['secure']"
sleep 0.9; t tap 540 $((2400 - NAV - $(u 24))); sleep 0.4
kl() { local p; p="$(node -e '
const L = require(process.argv[1] + "/src/mobile/osklayout.js"), U = 1080 / 411, px = v => Math.round(v * U);
const [want, page = "letters"] = process.argv.slice(2), h = 4 * px(52);
const keys = L.place(page, "text", false, 1080, h), key = keys.find(k => k.label === want) || keys.find(k => k.kind === want);
const top = 2400 - px(28) - px(48) - px(6) - (h + px(8));
console.log(Math.round(key.x + key.width / 2), Math.round(top + key.y + key.height / 2));' "$root" "$@")"
    # shellcheck disable=SC2086
    t tap $p; sleep 0.04; }
for c in p a s s space shift w o r d page; do kl "$c"; done; kl 1 symbols; shot lockletters; kl enter symbols
want "a password on the letters unlocks" "not s['locked']"
[ "$(received | tail -1)" = "pass Word1" ] && ok "with its space and its capital" || bad "PAM got: $(received | tail -1)"
call lockscreen lock; want "locked again, by logind's way in" "s['secure']"
call lockscreen unlock; sleep 0.3; want "IPC cannot unlock" "s['locked'] and s['secure']"
sleep 0.3; t tap 540 $((2400 - NAV - $(u 24))); sleep 0.4          # back to the PIN pad
n="$(received | wc -l)"
for _ in 1 2 3 4 5; do pin "0000>"; sleep 0.45; done
[ "$(received | wc -l)" -eq $((n + 5)) ] && ok "five wrong PINs are all asked about" || bad "PAM was asked $(( $(received | wc -l) - n )) times"
pin "2580>"; sleep 0.6; shot lockout
if [ "$(received | wc -l)" -eq $((n + 5)) ] && is "s['locked'] and s['secure']"; then ok "the sixth has to wait: even the right one is not tried"; else bad "the wait after five wrong PINs"; fi

echo "── the log ──"
if grep -E "TypeError|ReferenceError|is not a type|Binding loop|Unable to assign|Cannot (read|assign|call)|src/mobile/.*(WARN|rror)" "$W/qs.log" | grep -v textinput; then bad "QML complaints (above)"; else ok "no QML complaint in the whole run"; fi
[ -z "$(headless_privileged_calls)" ] && ok "no privilege helper was called" || bad "privileged calls: $(headless_privileged_calls)"

echo "── at compositor scale 2 ──"
kill "$qs" 2>/dev/null; wait "$qs" 2>/dev/null
# A shell killed while it held the lock locks again when it starts.
rime-shell-mobile > "$W/qs2.log" 2>&1 & qs=$!
until_ 20 is "s['ready'] and s['secure']" && ok "a shell killed on the lock comes back locked" || bad "restart while locked (state: $(state))"
"$rr" --output HEADLESS-1 --scale 2; sleep 1
pin "2580>"; want "unlocked, at scale 2" "not s['locked']"
sleep 0.5; shot scale2
mark Gamma; t tap 664 1955; want "the same tile is in the same place" "s['view'] == 'app' and s['apps'][0] == 'Gamma'"
if until_ 3 said Gamma '{"size":[540,'; then ok "the app is laid out at scale 2"; else bad "the app's size at scale 2"; fi
t tap 500 $((BAR + 500)); want "its field brings the keyboard" "s['keyboard']"
typed "ok"; heard "which types" Gamma '{"text":"ok"}'; shot scale2keyboard
home_; want "and the pill goes home" "s['view'] == 'home'"

echo
echo "run-mobile-shell-test: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
