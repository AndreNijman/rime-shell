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
#    * back, from either edge
#    * the same phone at compositor scale 1, and with buttons instead of swipes
#
#  SHOTS=<dir> keeps a picture of every screen.
#  PART=apps|system|restart runs one part; none needs another, and they may run
#  side by side. Without it, all three.
#  RIME_TOUCH_SHIM=<.so> uses a shim already built; otherwise it is compiled
#  here, which needs the headers of the wlroots labwc was built with.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 node

case "${PART:-}" in ""|apps|system|restart) ;; *) echo "PART is apps, system or restart"; exit 2 ;; esac
part() { [ -z "${PART:-}" ] || [ "$PART" = "$1" ]; }

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

real_labwc="$(command -v labwc)"
headless_begin
W="$HEADLESS_W"
qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; pkill -f "^/bin/sh $W/bin/hypridle" 2>/dev/null; headless_cleanup; }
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
# And a wall clock a test can move (clock-shim.c), for what a sleep does to one.
clock="${RIME_CLOCK_SHIM:-}"
if [ -z "$clock" ] && command -v "${CC:-cc}" >/dev/null; then
    clock="$W/clock-shim.so"; "${CC:-cc}" -shared -fPIC -O1 -o "$clock" "$here/clock-shim.c" || { echo "FAIL: the clock shim did not compile"; exit 1; }
fi
[ -n "$clock" ] || echo "SKIP: no compiler for the clock shim"
export RIME_CLOCK_SHIFT="$W/shift"; echo 0 > "$W/shift"
mkfifo "$W/touch"
# The phone's own labwc files, less autostart: the shell is started below.
mkdir "$W/labwc"
cp "$root/dots-extra/mobile/labwc/rc.xml" "$root/dots-extra/mobile/labwc/environment" "$W/labwc/"
sed -i 's/mapToOutput="DSI-1"/mapToOutput="HEADLESS-1"/' "$W/labwc/rc.xml"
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
mkdir -p "$tree/dots-extra"; cp -r "$root/dots-extra/mobile" "$tree/dots-extra/"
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
    printf '#!/bin/sh\n[ ! -e "%s/slow" ] || sleep 17\nPROBE_NAME=%s QS_APP_ID=%s exec quickshell -p "%s/mobile-probe-app.qml" >> "%s/%s.log" 2>&1\n' "$W" "$a" "$a" "$here" "$W" "$a" > "$W/bin/$a"
    chmod +x "$W/bin/$a"; : > "$W/$a.log"
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n' "$a" "$W/bin/$a" > "$apps/$a.desktop"
done
printf '#!/bin/sh\necho "$*" >> "%s/inhibit.log"\nexec sleep 45\n' "$W" > "$W/bin/systemd-inhibit"; chmod +x "$W/bin/systemd-inhibit"; : > "$W/inhibit.log"
# The panel's power, as the real one says and sets it.
echo on > "$W/panel-is"; printf '#!/bin/sh\ncase "$1" in "") echo "HEADLESS-1 $(cat "%s")" ;; --on) echo on > "%s" ;; --off) echo off > "%s" ;; esac\n' "$W/panel-is" "$W/panel-is" "$W/panel-is" > "$W/bin/wlopm"; chmod +x "$W/bin/wlopm"
panel() { [ "$(cat "$W/panel-is")" = "$1" ]; }
# A script keeps its own name, which is what the shell goes by.
printf '#!/bin/sh\nwhile sleep 0.5; do :; done\n' > "$W/bin/hypridle"; chmod +x "$W/bin/hypridle"
# logind is told when the screen goes off; never this machine's.
# What is on the clipboard: its kinds are all the shell may ask for.
printf '#!/bin/sh\n[ "$*" = --list-types ] && [ -e "%s/copied" ] && echo "text/plain;charset=utf-8"\n' "$W" > "$W/bin/wl-paste"; chmod +x "$W/bin/wl-paste"
printf '#!/bin/sh\necho "$*" >> "%s/busctl.log"\n' "$W" > "$W/bin/busctl"; chmod +x "$W/bin/busctl"; : > "$W/busctl.log"
# A phone whose only light the kernel lists is the torch: brightnessctl answers with that.
rm -f "$W/bin/brightnessctl"; printf '#!/bin/sh\n[ "$*" = -m ] && echo "white:torch,leds,0,0%%,255" || echo "$*" >> "%s/light.log"\n' "$W" > "$W/bin/brightnessctl"; chmod +x "$W/bin/brightnessctl"; : > "$W/light.log"
mkdir -p "$W/leds/white:torch"; echo 0 > "$W/leds/white:torch/brightness"; echo 255 > "$W/leds/white:torch/max_brightness"
# The motor: it writes down what would be felt.
printf '#!/bin/sh\necho ready\nexec cat >> "%s/felt.log"\n' "$W" > "$W/bin/motor"; chmod +x "$W/bin/motor"; : > "$W/felt.log"
export RIME_HAPTICS="$W/bin/motor"
printf '#!/bin/sh\necho "$*" >> "%s/rime.log"\n' "$W" > "$W/bin/rime"; chmod +x "$W/bin/rime"; : > "$W/rime.log"
printf '[Desktop Entry]\nType=Application\nName=Never\nExec=true\n' > "$apps/Never.desktop"
cat > "$W/bin/droid" <<DROID
#!/bin/bash
trap 'kill \$app' TERM
if [ "\$1" != now ]; then
    QS_APP_ID=Waydroid quickshell -p "$here/mobile-probe-app.qml" > /dev/null 2>&1 & app=\$!
    sleep 3; kill \$app; : > "$W/measured"; sleep 14
fi
PROBE_NAME=Droid QS_APP_ID=waydroid.org.probe quickshell -p "$here/mobile-probe-app.qml" > "$W/Droid.log" 2>&1 & app=\$!
wait \$app
DROID
chmod +x "$W/bin/droid"
printf '[Desktop Entry]\nType=Application\nName=Zoid\nExec=%s\n' "$W/bin/droid" > "$apps/waydroid.org.probe.desktop"
# As many as a phone in use has. None is one the dock is made for, so its four are the first four.
for a in Oak Pine Quince Rowan Spruce Teak Umbra Vine Willow Xylem Yew Zinnia; do
    for i in 1 2 3 4 5 6 7 8; do printf '[Desktop Entry]\nType=Application\nName=%s %s\nExec=true\n' "$a" "$i" > "$apps/$a$i.desktop"; done
done

# No wallpaper chosen: the launcher's own is what this is about.
wall="$HOME/.config/rime-shell/src/user_data/wallpaper.json"
rm -f "$wall"

headless_start labwc 1080x2400 || exit 0
rr="$(headless_real_wlr_randr)"
# As the phone's autostart sets it: 432x960 to an app.
# The shell sets the scale and turns the screen with it, here for real.
ln -sf "$rr" "$W/bin/wlr-randr"
"$rr" --output HEADLESS-1 --scale 2.5 || { echo "FAIL: no scale 2.5"; exit 1; }
SCALE=2.5

# Two packages' lists of what "back" is to their apps, and a file that is no list.
export XDG_CONFIG_DIRS="$W/xdg-first:$W/xdg"
mkdir -p "$W/xdg/rime-shell/mobile-back.d" "$W/xdg-first/rime-shell/mobile-back.d"
echo '{"Gamma": "Alt+Left", "Bet*": "Alt+Left"}' > "$W/xdg/rime-shell/mobile-back.d/10-a.json"
echo '{"Gam*": "Alt+Left"' > "$W/xdg/rime-shell/mobile-back.d/20-broken.json"
echo '{"Gamma": "Escape"}' > "$W/xdg-first/rime-shell/mobile-back.d/10-b.json"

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
# felt <label> <ticks>: these and no others, since `still`
still() { : > "$W/felt.log"; }
felt() { if until_ 2 eval '[ "$(paste -sd, "$W/felt.log")" = "'"$2"'" ]'; then ok "$1"; else bad "$1 (felt: $(paste -sd, "$W/felt.log"))"; fi; }
shot() { [ -n "${SHOTS:-}" ] && command -v grim >/dev/null && { mkdir -p "$SHOTS"; sleep 0.15; PATH="${PATH#"$W/bin:"}" grim "$SHOTS/$1.png"; }; return 0; }

# Sizes in the shell's own unit, 1/411 of the width, whatever the scale.
# In pixels of the panel; the shell rounds them in the compositor's.
u() { python3 -c 'import sys
s = float(sys.argv[1]); print(*(round(round(float(v) * 1080 / s / 411) * s) for v in sys.argv[2:]))' "$SCALE" "$@"; }
# front <label> <app id>: what the shell writes down for the programs that pause the others
front() { if until_ 2 eval '[ "$(cat "$XDG_RUNTIME_DIR/rime-mobile/front")" = "'"$2"'" ]'; then ok "$1"; else bad "$1 (front: $(cat "$XDG_RUNTIME_DIR/rime-mobile/front"))"; fi; }
# room <heights in units...>: "width,height" an app is left with, in its own pixels
room() { python3 -c 'import sys
s = float(sys.argv[1]); print("%d,%d" % (1080 / s, 2400 / s - sum(round(float(v) * 1080 / s / 411) for v in sys.argv[2:])))' "$SCALE" 40 28 "$@"; }
# app <x> <y>: the panel's pixels, in the app's own
app() { python3 -c 'import sys
s = float(sys.argv[1]); print(",".join(str(round(float(v) / s)) for v in sys.argv[2:]))' "$SCALE" "$@"; }
read -r BAR NAV <<<"$(u 40 28)"
# k <key> [page] [purpose] [control]: where that key is, asked of the shell's own layout
k() { node -e '
const L = require(process.argv[1] + "/src/mobile/osklayout.js"), S = Number(process.argv[2]), px = v => Math.round(v * 1080 / S / 411) * S;
const [want, page = "letters", purpose = "text", control = ""] = process.argv.slice(3), rows = control ? 5 : 4;
const width = 1080 - 2 * px(3), height = rows * px(52), keys = L.place(page, purpose, !!control, width, height);
const key = keys.find(k => k.label === want) || keys.find(k => k.kind === want);
const top = 2400 - px(28) - (rows * px(52) + px(8) + px(6)) + px(4);
console.log(Math.round(px(3) + key.x + key.width / 2), Math.round(top + key.y + key.height / 2));' "$root" "$SCALE" "$@"; }
# offer <0 left, 1 middle, 2 right>: one of the words above the keys
offer() { sleep 0.3; t tap $(( 180 + 360 * $1 )) $((2400 - $(u 28) - 4 * $(u 52) - $(u 8) - $(u 6) - $(u 22))); }
typedlast() { until_ 3 eval 'tail -c +$(( ${at['"$1"']} + 1 )) "$W/'"$1"'.log" | grep -qE "\"text\":\"([^\"]* )?'"$2"'\""'; }
words="$HOME/.config/rime-shell/src/user_data/mobile-words.json"
key() { local x y; read -r x y <<<"$(k "$@")"; t tap "$x" "$y"; sleep 0.04; }
typed() { local i; for ((i = 0; i < ${#1}; i++)); do key "${1:i:1}"; done; }
# pin <digits>: on the lock's pad ("<" backspace, ">" enter)
pin() { local i args=() c n x y x0 y0 dx dy; read -r x0 y0 dx dy <<<"$(u 91 415 114.5 99)"
    for ((i = 0; i < ${#1}; i++)); do
        c="${1:i:1}"; case "$c" in 0) n=10 ;; "<") n=9 ;; ">") n=11 ;; *) n=$((c - 1)) ;; esac
        x=$(( x0 + (n % 3) * dx )); y=$(( y0 + (n / 3) * dy ))
        args+=(tap "$x" "$y" "then" wait 60 "then")
    done
    t "${args[@]}" wait 1; }
EDGE=2385
ask_()      { t swipe 540 1900 540 1100 150; sleep 0.6; }       # the lock's way in
home_()     { t swipe 540 $EDGE 540 1300 120; }
switcher_() { t swipe 540 $EDGE 540 1650 350 200; }
back_()     { t swipe "${1:-5}" 1200 "${2:-400}" 1200 150; }
FIELD=$((BAR + 675))        # the probe app's text field
# The dock's four, and a place of the home grid: columns from the left, rows from the dock up.
DOCK=$((2400 - $(u 78)))
tile() { t tap $(( 134 + 211 * $1 )) $DOCK; }
search_() { t tap "$(u 363)" $DOCK; }
cx() { echo $(( 150 + 260 * $1 )); }
cy() { echo $(( 2400 - $(u 209) - $(u 102) * $1 )); }
carry() { t press "$1" "$2" 600 "then" on "$1" "$2" "$3" "$4" 300 "then" wait 100 "then" up; sleep 0.3; }

# Drawn as with a GPU, wherever this runs. QT_QUICK_BACKEND=software is a phone without.
export QT_QUICK_BACKEND="${QT_QUICK_BACKEND-}"

echo "── start ──"
# As at boot, where nothing has asked for a password yet.
export RIME_SHELL_START_LOCKED=1
LD_PRELOAD="$clock" rime-shell-mobile > "$W/qs.log" 2>&1 &
qs=$!
until_ 20 is "s['ready']"; is "s['locked'] and s['secure']" && ok "it starts locked, and has nothing else up before that" || bad "it started unlocked (state: $(state))"
if until_ 20 is "s['ready'] and s['keyboardReady']"; then ok "the shell says it is ready, with its keyboard"; else bad "not ready after 20 s"; tail -20 "$W/qs.log"; exit 1; fi
until_ 5 grep -q "touchscreen added" "$W/comp.log" || { bad "the compositor has no touchscreen"; exit 1; }
grep -q "\"$tree/src/mobile/wallpaper.jpg\"" "$wall" && grep -q '#9ecaff' "$HOME/.cache/rime-shell/colors.json" && ok "with Rime's wallpaper and its colours" || bad "the wallpaper: $(cat "$wall")"
# Asked again while the picture is still coming in.
same_() { grim -c -t ppm "$W/with.ppm"; grim -t ppm "$W/without.ppm"; [ -s "$W/with.ppm" ] && cmp -s "$W/with.ppm" "$W/without.ppm"; }
if until_ 5 same_; then ok "and no pointer"; else bad "a pointer on the screen"; fi
wtype -k XF86PowerOff; want "the power key turns the screen off, locked as it is" "s['screen'] == 'off'"; sleep 2.5
[ -z "$(grim -s 0.2 -t ppm - | tail -c +16 | tr -d '\000' | head -c 1)" ] && ok "and black, where the panel stays lit" || bad "a lit panel while it is off"
t tap 540 1200; want "and a touch wakes it" "s['screen'] == 'awake' and s['locked']"
wtype -k XF86PowerOff; want "after which the power key turns it off at once" "s['screen'] == 'off'"; sleep 2.5
wtype -P XF86PowerOff -s 2500 -p XF86PowerOff & held=$!
want "its press wakes the screen" "s['screen'] == 'awake'"; wait "$held"; sleep 0.8
is "s['screen'] == 'awake'" && ok "and letting go, however late, leaves it on" || bad "letting go of the power key turned the screen off again"
wtype -k XF86PowerOff; want "the next press turns it off" "s['screen'] == 'off'"; sleep 2.5
wtype -k XF86PowerOff; want "and a short one wakes it" "s['screen'] == 'awake'"; sleep 0.5
is "s['screen'] == 'awake'" && ok "for good" || bad "a short press woke the screen and turned it off again"
wtype -k XF86PowerOff; want "off once more" "s['screen'] == 'off'"; until_ 3 panel off || bad "the panel is still lit"
# With Qt's plain loop (no Rime.Frames) a lock whose output goes and comes back ends
# in a protocol error, whatever the shell does. The phone and CI have the other.
frames=; IFS=: read -ra dirs <<<"${QML_IMPORT_PATH:-}"; for d in "${dirs[@]}"; do [ ! -f "$d/Rime/Frames/qmldir" ] || frames=1; done
if [ -z "$clock" ] || [ -z "$frames" ]; then echo "SKIP: an output made anew needs Rime.Frames and a compiler"
else
    # Over a sleep the time of day goes on and no timer does; and the compositor may
    # come out of it with a new output, which it lights.
    echo 25200 > "$W/shift"; wlr-randr --output HEADLESS-1 --off; sleep 0.3; echo on > "$W/panel-is"; wlr-randr --output HEADLESS-1 --on --scale 1
    until_ 5 panel off && sleep 0.5 && is "s['screen'] == 'off'" && ok "an output made anew by a sleep is put out again" || bad "the panel is $(cat "$W/panel-is") (state: $(state))"
    wtype -k XF86PowerOff; want "one press lights it" "s['screen'] == 'awake'"
    is "s['clock'] in ('$(date -d '+7 hours' +%H:%M)', '$(date -d '+7 hours -1 minute' +%H:%M)')" && ok "with the right time at once" || bad "the clock (state: $(state))"
    until_ 5 eval 'wlr-randr | grep -q "Scale: 2.5"' && ok "at the size apps had" || bad "$(wlr-randr | grep Scale)"
    echo 0 > "$W/shift"
fi
until_ 3 panel on || bad "the panel stayed off"; sleep 0.5; echo off > "$W/panel-is"
wtype -k XF86PowerOff; until_ 5 panel on && is "s['screen'] == 'awake'" && ok "and one that went dark unasked is lit by the first press" || bad "the panel is $(cat "$W/panel-is") (state: $(state))"
grep -q after_sleep "$root/dots-extra/mobile/hypridle.conf" && bad "hypridle lights the screen after every sleep" || ok "and a sleep's end does not"
(
    export HOME="$W/other"; u="$HOME/.config/rime-shell/src/user_data/wallpaper.json"; mkdir -p "${u%/*}"
    start() { RIME_SHELL_QUICKSHELL=true rime-shell-mobile; }
    # What draws, by whether there is a GPU, and as it was told.
    printf '#!/bin/sh\necho "[$QT_QUICK_BACKEND]" >> "%s/drawn"\n' "$W" > "$W/bin/drawn"; chmod +x "$W/bin/drawn"; mkdir -p "$W/dri"
    on() { RIME_DRI_DIR="$W/dri" RIME_SHELL_QUICKSHELL=drawn rime-shell-mobile; }
    ( unset QT_QUICK_BACKEND; on; touch "$W/dri/renderD128"; on ); rm "$W/dri/renderD128"; QT_QUICK_BACKEND='' on
    [ "$(tr -d '\n' < "$W/drawn")" = "[software][][]" ] || { echo "which backend: $(cat "$W/drawn")"; exit 1; }
    # Which render loop, by whether Rime.Frames is there, and as it was told.
    printf '#!/bin/sh\necho "[$QSG_RENDER_LOOP]" >> "%s/loop"\n' "$W" > "$W/bin/loop"; mkdir -p "$W/qml/Rime/Frames"; : > "$W/qml/Rime/Frames/qmldir"
    chmod +x "$W/bin/loop"; loop() { RIME_SHELL_QUICKSHELL=loop rime-shell-mobile; }
    ( unset QSG_RENDER_LOOP; export QML_IMPORT_PATH=/none QML2_IMPORT_PATH=; loop; QML_IMPORT_PATH="/none:$W/qml" loop; QSG_RENDER_LOOP=threaded loop )
    [ "$(tr -d '\n' < "$W/loop")" = "[basic][][threaded]" ] || { echo "which loop: $(cat "$W/loop")"; exit 1; }
    # Letters in greys, for the shell and what it starts, unless told otherwise.
    printf '#!/bin/sh\necho "[$QSG_DISTANCEFIELD_ANTIALIASING]" >> "%s/letters"\n' "$W" > "$W/bin/letters"; chmod +x "$W/bin/letters"
    ( unset QSG_DISTANCEFIELD_ANTIALIASING; RIME_SHELL_QUICKSHELL=letters rime-shell-mobile; QSG_DISTANCEFIELD_ANTIALIASING=subpixel RIME_SHELL_QUICKSHELL=letters rime-shell-mobile )
    [ "$(tr -d '\n' < "$W/letters")" = "[gray][subpixel]" ] || { echo "letters: $(cat "$W/letters")"; exit 1; }
    # The panel's highest rate at its own size, set before the shell starts; one there already is left alone.
    mkdir "$W/rate"; printf '#!/bin/sh\n[ $# -eq 0 ] || { echo "$*" >> "%s/panel"; exit; }\ncat "%s/modes"\n' "$W" "$W" > "$W/rate/wlr-randr"; chmod +x "$W/rate/wlr-randr"
    printf '#!/bin/sh\necho shell >> "%s/panel"\n' "$W" > "$W/bin/panel"; chmod +x "$W/bin/panel"
    modes() { printf 'DSI-1 "Panel"\n  Modes:\n    1080x2400 px, 60.000000 Hz (preferred%s)\n    1080x2400 px, 90.000000 Hz%s\n    720x1600 px, 120.000000 Hz\n' "$1" "$2" > "$W/modes"
              PATH="$W/rate:$PATH" RIME_SHELL_QUICKSHELL=panel rime-shell-mobile; }
    modes ", current" ""; modes "" " (current)"
    [ "$(tr '\n' ';' < "$W/panel")" = "--output DSI-1 --mode 1080x2400@90.000000Hz;shell;shell;" ] || { echo "the panel: $(cat "$W/panel")"; exit 1; }
    # Where apps put themselves is there before the shell looks for it.
    ( unset XDG_DATA_HOME; start ); [ -d "$HOME/.local/share/applications" ] || { echo "no folder for new apps"; exit 1; }
    echo '{"currentWall":"/old/rime-shell-default-0.png"}' > "$u"; start; grep -q mobile/wallpaper.jpg "$u" || exit 1
    echo '{"currentWall":"/mine.jpg"}' > "$u"; start; grep -q /mine.jpg "$u"
) && ok "the old default gives way to it, a chosen one stays; no GPU is Qt's own painter; the loop that is not late; the panel at its best before that, and a folder for new apps" || bad "which wallpaper gives way, or what draws"
sleep 0.7; ask_; pin "2580>"; want "the PIN lets it in" "not s['locked'] and not s['secure']"; : > "$tree/pam.d/received"
# Before any app has had the keyboard.
sleep 0.7; t swipe 540 1300 540 600 180; want "every app, first thing" "s['drawer'] == 1"
t tap 540 $DOCK; want "and Search has the keyboard at once" "s['keyboard']"
back_; want "put away" "not s['keyboard']"; back_; want "home" "s['drawer'] == 0 and s['view'] == 'home'"
sleep 0.7; shot home

if part apps; then
echo "── an app ──"
mark Alpha; tile 0
want "a tap on its icon opens the app" "s['view'] == 'app' and s['apps'] == ['Alpha']"; front "and it is named as the one in front" Alpha
if [ "$(grep -cx "ui boost 1200" "$W/rime.log")" = 1 ]; then ok "the processor is asked to hurry for it, once"; else bad "asked of rime: $(cat "$W/rime.log")"; fi
heard "it is given the space between the strips" Alpha "{\"size\":[$(room)]}"
want "the full-screen layer is unmapped behind it" "not s['stage']"
t tap 500 1000
heard "a touch reaches it, where it was" Alpha "{\"touch\":[$(app 500 $((1000 - BAR)))]}"
strips_() { [ "$(for y in 2 950; do grim -s 1 -g "6,$y 1x1" -t ppm - | tail -c 3 | od -An -tu1; done | tr -s ' \n' ' ')" = "$1" ]; }
until_ 5 strips_ " 32 80 128 32 80 128 " && ok "the strips over and under it take its colour" || bad "the strips' colour"
shot app
t tap 175 1380; heard "it opens a dialog in a window of its own" Alpha '{"dialog":true}'; sleep 0.6; shot dialog
want "which is no app of its own" "s['view'] == 'app' and s['apps'] == ['Alpha']"
heard "and goes again" Alpha '{"dialog":false}'; want "back to the app" "s['view'] == 'app' and s['apps'] == ['Alpha']"

echo "── the keyboard ──"
mark Alpha; t tap 500 $FIELD
want "a text field brings the keyboard" "s['keyboard']"
heard "and the app makes room for it" Alpha "{\"size\":[$(room 52 52 52 52 8 6 44)]}"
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
t press $(k e) 650 "then" on $(k e) $(k r) 150 "then" up
heard "a held key gives its accents, beside its digit" Alpha '{"text":"heytoQuABcè"}'
key page; shot symbols; key 7 symbols; key "@" symbols; key page symbols
heard "the symbols page types" Alpha '{"text":"heytoQuABcè7@"}'
# shellcheck disable=SC2046
t hold $(k backspace) 900; sleep 0.3
if until_ 2 said Alpha '{"text":"heytoQuABcè7"}' && said Alpha '{"text":"heytoQ"}'; then ok "backspace held keeps going"; else bad "backspace held"; fi
key enter
if until_ 3 said Alpha '{"enter":'; then ok "Enter reaches the app"; else bad "Enter did not reach the app"; fi
shot keyboard
mark Alpha; still; typed "zzok"; sleep 0.4; felt "each key is felt" "8 30,8 30,8 30,8 30"
if said Alpha '{"field":true}' && tail -c +$(( ${at[Alpha]} + 1 )) "$W/Alpha.log" | grep -q '"text":".*zzok"' && ! said Alpha '{"size":'; then ok "a field left and entered again at once keeps the keyboard, and every key"
else bad "a field entered again: $(tail -c +$(( ${at[Alpha]} + 1 )) "$W/Alpha.log" | grep PROBE | tail -6 | tr '\n' ' ')"; fi
mark Alpha; t tap 965 $((2400 - NAV / 2))
want "its button puts it away" "not s['keyboard']"
heard "and the app has the room back" Alpha "{\"size\":[$(room)]}"
t tap 965 $((2400 - NAV / 2)); want "and brings it back" "s['keyboard']"
mark Alpha
# shellcheck disable=SC2046
t hold $(k t) 650
if until_ 3 eval 'tail -c +$(( ${at[Alpha]} + 1 )) "$W/Alpha.log" | grep -q "zzok5\""'; then ok "a held key of the top row gives its digit"; else bad "the digit"; fi
read -r x y <<<"$(k t)"
mark Alpha; t swipe "$x" "$y" "$x" $((y + $(u 110))) 150; want "a finger down across the keys puts them away" "not s['keyboard']"
sleep 0.2; if said Alpha '{"text":'; then bad "and typed on its way"; else ok "and types nothing"; fi
t tap 965 $((2400 - NAV / 2)); want "back once more" "s['keyboard']"

echo "── the words above the keys ──"
mark Alpha; key space; typed "teh"; shot words; offer 1
if typedlast Alpha "the "; then ok "a slip is put right with one tap, and a space after it"; else bad "teh became: $(grep PROBE "$W/Alpha.log" | tail -2 | tr '\n' ' ')"; fi
key .; if typedlast Alpha "the\. "; then ok "a full stop goes up against the word"; else bad "the full stop: $(grep PROBE "$W/Alpha.log" | tail -2 | tr '\n' ' ')"; fi
for _ in 1 2; do typed "zorbla"; key space; sleep 0.1; done; typed "zor"; offer 1
if typedlast Alpha "zorbla zorbla zorbla "; then ok "a word typed twice is offered"; else bad "zorbla: $(grep PROBE "$W/Alpha.log" | tail -2 | tr '\n' ' ')"; fi

echo "── whole words, slid away ──"
# In the seconds after a slip the finger brings them back itself.
typed "one"; key space; typed "two"; key space; typed "three"; sleep 0.3
read -r x y <<<"$(k backspace)"; w=$(u 26)
mark Alpha; still; t press "$x" "$y" 60 "then" on "$x" "$y" $((x - w * 5 / 2)) "$y" 200 "then" wait 150 "then" up
if typedlast Alpha "one "; then ok "slid left on Backspace, a word goes for each step"; else bad "slid left: $(grep PROBE "$W/Alpha.log" | tail -3 | tr '\n' ' ')"; fi
felt "each of them felt" "8 30,10 40,10 40"; shot undo
mark Alpha; offer 1
if typedlast Alpha "three"; then ok "Undo has every letter back"; else bad "Undo: $(grep PROBE "$W/Alpha.log" | tail -3 | tr '\n' ' ')"; fi
mark Alpha; t press "$x" "$y" 60 "then" on "$x" "$y" $((x - w * 5 / 2)) "$y" 200 "then" wait 100 "then" on $((x - w * 5 / 2)) "$y" $((x - w * 3 / 2)) "$y" 200 "then" wait 100 "then" up
if typedlast Alpha "two "; then ok "slid back, the last one returns"; else bad "slid back: $(grep PROBE "$W/Alpha.log" | tail -3 | tr '\n' ' ')"; fi
mark Alpha; key a; offer 1; sleep 0.3
if tail -c +$(( ${at[Alpha]} + 1 )) "$W/Alpha.log" | grep -q "three"; then bad "Undo stayed after a new letter"; else ok "a new letter ends what Undo can bring back"; fi
# Before a letter is typed: the next word, Paste where something was copied, and emoji.
key .; key space; sleep 0.2; mark Alpha; offer 1
if typedlast Alpha "I "; then ok "with nothing typed yet there is a next word"; else bad "the next word: $(grep PROBE "$W/Alpha.log" | tail -2 | tr '\n' ' ')"; fi
smile="60 $((2400 - $(u 28) - 4 * $(u 52) - $(u 8) - $(u 6) - $(u 22)))"
# shellcheck disable=SC2086
{ mark Alpha; t tap $smile; sleep 0.5; shot emoji; t tap 70 $((2400 - $(u 28) - 4 * $(u 52) - $(u 8) - $(u 6) + $(u 26))); }
if typedlast Alpha "😀"; then ok "the sign at the left has the emoji"; else bad "the emoji: $(grep PROBE "$W/Alpha.log" | tail -2 | tr '\n' ' ')"; fi
mark Alpha; key page; sleep 0.3; key b; if typedlast Alpha "😀b"; then ok "and ABC the letters"; else bad "the letters: $(grep PROBE "$W/Alpha.log" | tail -2 | tr '\n' ' ')"; fi
[ "$(cat "${words%words.json}emoji.json" 2>/dev/null)" = '["😀"]' ] && ok "the last ones are kept" || bad "the last emoji: $(cat "${words%words.json}emoji.json" 2>&1)"
touch "$W/copied"; typed zz; sleep 0.6; mark Alpha; shot paste; offer 1; heard "in a field entered after something was copied: Paste" Alpha '{"ctrl":86}'
typed zz; sleep 0.6; key b; sleep 0.2; mark Alpha; offer 1; sleep 0.4
if said Alpha '{"ctrl":86}'; then bad "Paste stayed after a letter"; else ok "until a letter is typed"; fi; rm "$W/copied"

read -r x y <<<"$(k f)"
above() { grim -g "$(python3 -c 'import sys; s, x, y = map(float, sys.argv[1:]); print("%d,%d 40x20" % (x / s - 20, y / s))' "$SCALE" "$x" $((y - $(u 62))))" -t ppm - | md5sum; }
sleep 0.3; was=$(above); t press "$x" "$y" 120; [ "$(above)" != "$was" ] && ok "a pressed letter shows above the finger" || bad "no letter above the finger"; shot popup
t up; sleep 0.3; [ "$(above)" = "$was" ] && ok "and goes with it" || bad "the letter stayed"

echo "── back ──"
mark Alpha; back_; want "from the side, with the keyboard up: the keyboard goes" "not s['keyboard'] and s['view'] == 'app'"
if until_ 3 grep -q '"zorbla":3' "$words" && [ "$(stat -c %a "$words")" = 600 ]; then ok "what it learned is kept, for this person only"; else bad "the learned words: $(ls -l "$words"; cat "$words")"; fi
sleep 0.3; if said Alpha '{"alt":'; then bad "and the app was told to go back as well"; else ok "and that is all"; fi
mark Alpha; still; back_; heard "again: the app is told to go back" Alpha '{"alt":"left"}'; felt "a swipe back says when it is far enough" "16 55"
still; t press 5 1200 50 "then" on 5 1200 300 1200 100 "then" on 300 1200 40 1200 100 "then" on 40 1200 300 1200 100 "then" on 300 1200 8 1200 100 "then" up; felt "once, however the finger wavers" "16 55"
mark Alpha; back_ 1075 700; heard "from the other side too" Alpha '{"alt":"left"}'
mark Alpha; t drag 5 1200 300 1200 150 "then" on 300 1200 60 1200 200 "then" up; sleep 0.4
if said Alpha '{"alt":'; then bad "turned round before it was lifted, it went back"; else ok "turned round before it is lifted, it is nothing"; fi
mark Alpha; t tap 60 1200; heard "a tap just inside the edge is the app's" Alpha '{"touch":[24,'

echo "── the pill ──"
still; switcher_; want "up and stop: the switcher" "s['view'] == 'switcher' and not s['keyboard']"; shot switcher; felt "felt as it stops" "16 55"
t tap 540 1100; want "a tap on the card: the app again" "s['view'] == 'app' and not s['stage']"
t swipe 540 $EDGE 540 2100 250; want "a short drag still going up as it is let go: home" "s['view'] == 'home'"
switcher_; want "up and stop from home: the switcher" "s['view'] == 'switcher'"
back_; want "back from there: home" "s['view'] == 'home'"
mark Beta; tile 1; want "a second app" "s['view'] == 'app' and s['apps'] == ['Beta', 'Alpha']"
heard "is drawn at full size" Beta "{\"size\":[$(room)]}"
mark Alpha; still; t swipe 400 $EDGE 900 $EDGE 150
want "right along the strip: the app before" "s['view'] == 'app' and s['front'] == 'Alpha'"; felt "another app is a tick" "10 40"
t swipe 700 $EDGE 200 $EDGE 150; want "left: back again" "s['view'] == 'app' and s['front'] == 'Beta'"
t swipe 400 $EDGE 900 $EDGE 150; want "and right once more" "s['front'] == 'Alpha'"
is "s['apps'] == ['Beta', 'Alpha']" && ok "the order holds while they are gone through" || bad "the order while going through them"
want "and three seconds later the one in front is the last used" "s['apps'] == ['Alpha', 'Beta'] and s['front'] == 'Alpha'"
t tap 600 1200; heard "which is the one touched now" Alpha '{"touch":[240,'
t swipe 540 $EDGE 540 2330 300 200; want "a small pull is nothing" "s['view'] == 'app' and s['apps'][0] == 'Alpha'"
tap_strip() { t tap 540 $EDGE; }; tap_strip; want "a tap on the strip is not a gesture" "s['view'] == 'app' and not s['stage']"
# A thumb needs about this long from one to the other.
lost=""
for n in 0 1 0 1 0 1; do
    home_; sleep 0.15; tile $n; a=Alpha; [ $n = 1 ] && a=Beta
    until_ 3 is "s['front'] == '$a' and not s['moving'] and s['drawer'] == 0" || lost="$lost $a"
done
[ -z "$lost" ] && ok "home and straight into the next app, six times over, loses no tap" || bad "lost taps:$lost (state: $(state))"
[ "$a" = Beta ] && { home_; sleep 0.15; tile 0; want "the first again" "s['front'] == 'Alpha'"; }
home_; sleep 0.4; t swipe 540 $EDGE 540 1500 900; want "the list pulled up while the app still lands on its icon: nothing is left moving" "s['drawer'] == 1"
home_; want "and closed" "s['drawer'] == 0"; tile 0; want "the first once more" "s['front'] == 'Alpha'"
t hold 540 $EDGE 700; want "the pill held over an app: the shade" "s['shade'] == 1"; sleep 0.4
t drag 540 $EDGE 540 $((EDGE - 500)) 200; want "up from the pill, the shade follows" "0.2 < s['shade'] < 0.97"; t up
want "and goes, with the app where it was" "s['shade'] == 0 and s['view'] == 'app' and not s['stage']"
home_; want "home, into its icon" "s['view'] == 'home' and s.get('icon')"
tile 2; want "a third app" "s['apps'] == ['Gamma', 'Alpha', 'Beta']"
switcher_; want "three cards" "s['view'] == 'switcher'"; shot switcher3
t swipe 300 1100 800 1100 250; want "sideways moves through them" "s['index'] == 1"
still; t swipe 540 1100 540 300 150; felt "felt where letting go throws a card away" "10 40"
if until_ 5 is "s['apps'] == ['Gamma', 'Beta']" && ! pgrep -f "PROBE_NAME=Alpha|$W/bin/Alpha" >/dev/null; then ok "a card thrown up closes its app"; else bad "the card thrown up (state: $(state))"; fi
want "and the switcher stays" "s['view'] == 'switcher'"
t swipe 540 1100 540 300 150; want "the next one too" "s['view'] == 'switcher' and len(s['apps']) == 1"
t tap 540 $((2400 - NAV - $(u 28) - $(u 24))); want "Close all closes the rest, and that is home" "s['view'] == 'home' and s['apps'] == []"

echo "── the drawer ──"
t hold 540 $EDGE 500; want "the pill held: quick settings, from below" "s['shade'] == 1"
back_; want "back closes them" "s['shade'] == 0 and s['view'] == 'home'"
t drag 540 $EDGE 540 $((EDGE - 700)) 200; want "up from the pill, the drawer follows" "0.2 < s['drawer'] < 0.9"; t up; want "and opens" "s['drawer'] == 1"
back_; want "and closes" "s['drawer'] == 0"
t swipe 540 1300 540 1150 40 300; sleep 0.6; want "a quick start that stops is no flick" "s['drawer'] == 0"
t swipe 540 1300 540 600 180; want "up from home: every app" "s['drawer'] == 1"; shot drawer
t swipe 300 20 300 1200 200; want "the shade comes over it" "s['shade'] == 1"; back_; want "and goes" "s['shade'] == 0 and s['drawer'] == 1"
t swipe 540 900 540 1700 200; want "pulled down, it goes" "s['drawer'] == 0"
search_; want "Search opens it with the keyboard" "s['drawer'] == 1 and s['keyboard']"
typed "bet"; sleep 0.3; shot search
mark Beta; key enter; want "typing finds an app, Enter opens it" "s['view'] == 'app' and s['apps'] == ['Beta'] and s['drawer'] == 0"
home_; want "home again" "s['view'] == 'home'"
still; t hold 767 $DOCK 700; want "a held icon offers more" "s['sheet'] == 'app'"; shot appsheet; felt "a hold is felt" "16 55"
t tap 400 600; want "a tap outside puts that away" "s['sheet'] == ''"
t hold 767 $DOCK 700; want "held again" "s['sheet'] == 'app'"; sleep 0.4
t swipe 540 2050 540 2110 400 200; sleep 0.5; want "pulled down a little, it comes back" "s['sheet'] == 'app' and s['shade'] == 0"
t swipe 540 2050 540 2250 90; want "pulled down, it goes" "s['sheet'] == '' and s['shade'] == 0"
tile 3; want "an app with no window shows its card" "s['launching']"
sleep 5; t tap 540 $((2400 - NAV - $(u 28) - $(u 24))); want "which can be cancelled" "not s['launching'] and s['view'] == 'home'"

echo "── a film ──"
call mobile turn landscape >/dev/null; is "not s['turned']" && ok "the home screen is not turned" || bad "home turned"
tile 1; want "an app" "s['view'] == 'app' and s['front'] == 'Beta'"
mark Beta; t tap 950 1080; heard "it goes full screen" Beta "{\"size\":[432,960]}"; want "as the shell sees" "s['film']"; shot film
call mobile turn landscape >/dev/null; want "it asks for the screen on its side" "s['turned']"
heard "and has it" Beta '{"size":[960,432]}'; shot turned
mark Beta; t tap 800 200; heard "a touch is turned with it" Beta '{"touch":[80,112]}'
mark Beta; t swipe 15 1200 700 1200 120; want "the pill is along the new lower edge, and goes home" "s['view'] == 'home'"
want "which stands the screen up again" "not s['turned']"
until_ 3 eval '"$rr" | grep -q "Transform: normal"' && ok "for real" || bad "the screen is still turned"
tile 1; want "the film again" "s['film']"; heard "upright" Beta "{\"size\":[432,960]}"; mark Beta
call mobile turn landscape >/dev/null; heard "turned" Beta '{"size":[960,432]}'
# The button is at 350,360 of the app: with the screen on its side that is off a panel's left edge by its foot.
mark Beta; t tap $(( (432 - 390) * 5 / 2 )) $(( 380 * 5 / 2 )); heard "it leaves full screen" Beta '{"film":false}'
want "and the screen stands up without being asked" "not s['turned'] and not s['film']"; sleep 0.5
t tap 950 $((1080 + BAR / 2)); want "full screen once more" "s['film']"
t tap 500 675; want "its field brings the keyboard" "s['keyboard']"; back_; want "back puts it away" "not s['keyboard'] and s['film']"
mark Beta; back_; heard "and from the side reaches a full-screen app" Beta '{"alt":"left"}'
t tap 950 975; want "not full screen" "not s['film']"
home_; want "home" "s['view'] == 'home'"

echo "── a hundred apps ──"
read -r FIRST LIKELY AZ <<<"$(u 35 103 383)"
t swipe 540 1300 540 600 180; want "every app" "s['drawer'] == 1"; shot apps
t press "$AZ" 600 50 "then" on "$AZ" 600 "$AZ" 1890 300 "then" up; sleep 0.2; shot letters
t tap 150 300; want "down the letters to the last: other apps are there" "s['launching'] and s['apps'] == ['Beta']"
back_; want "back gives up on one that shows nothing" "not s['launching']"
home_; want "home" "s['view'] == 'home'"; t swipe 540 1300 540 600 180; want "every app" "s['drawer'] == 1"
t press "$AZ" 1650 50 "then" on "$AZ" 1650 "$AZ" 300 300 "then" up; sleep 0.2
t tap 150 $((FIRST + BAR)); want "and up them to the first" "s['view'] == 'app' and s['front'] == 'Alpha'"
home_; want "home" "s['view'] == 'home'"; t swipe 540 1300 540 600 180; want "every app" "s['drawer'] == 1"
t tap 150 $((BAR + LIKELY)); want "the ones used most stand before them" "s['view'] == 'app' and s['front'] in ('Alpha', 'Beta', 'Gamma')"
home_; want "home" "s['view'] == 'home'"

echo "── while an app opens ──"
t tap 767 $DOCK "then" wait 60 "then" swipe 540 $EDGE 540 1500 60; want "a flick up as an app opens is home, at once" "not s['launching'] and s['view'] == 'home' and s['drawer'] == 0"
tile 3; sleep 0.8; t drag 540 $EDGE 540 $((EDGE - 300)) 150; want "the pill takes hold of an app that is opening" "s['launching'] and s['drawer'] == 0"
t on 540 $((EDGE - 300)) 540 $EDGE 200 "then" up; sleep 0.4; want "back down, it still opens" "s['launching'] and s['view'] == 'home'"
back_; want "back gives it up" "not s['launching'] and s['view'] == 'home' and s['drawer'] == 0"
is "'Gamma' not in s['apps']" || bad "the third app is still there"
: > "$W/slow"; tile 2; want "an app that is slow to start" "s['launching']"; front "is in front from the start" Gamma
until_ 17 is "not s['launching'] and s['notice'] == 'Gamma has not opened yet'" && ok "is said to be late" || bad "after 15 s (state: $(state))"
until_ 8 is "s['view'] == 'app' and s['front'] == 'Gamma' and not s['notice']" && ok "and opens when it comes" || bad "its late window (state: $(state))"
rm "$W/slow"; switcher_; t swipe 540 1100 540 300 150; want "closed again" "'Gamma' not in s['apps']"; home_; want "home" "s['view'] == 'home'"

echo "── an Android app ──"
# Android starts first: 17 s, and a window of its own that comes and goes.
DROID=waydroid.org.probe
call mobile open $DROID > /dev/null
until_ 6 test -e "$W/measured" && sleep 0.5 && is "s['launching'] and s['view'] == 'home'" && ok "Android's own window is not taken for the app" || bad "Android's own window (state: $(state))"
sleep 12; is "s['launching'] and not s['notice']" && ok "and the app is waited for, for as long as Android takes" || bad "after 15 s (state: $(state))"
front "in front all along" $DROID
if until_ 12 is "s['view'] == 'app' and s['front'] == '$DROID' and not s['launching']"; then ok "until it is there"; else bad "the Android app (state: $(state))"; fi
[ "$(call mobile waitFor $DROID)" = false ] && ok "one that is there is not waited for" || bad "waited for an app in front"
pkill -f "$W/bin/droid"; want "Android dies under it: home" "s['view'] == 'home' and '$DROID' not in s['apps']"
[ "$(call mobile waitFor $DROID)" = true ]; want "it is waited for again, from home" "s['launching']"
"$W/bin/droid" now & until_ 8 is "s['view'] == 'app' and s['front'] == '$DROID' and not s['launching']" && ok "and comes back" || bad "it did not come back (state: $(state))"
pkill -f "$W/bin/droid"; want "home again" "s['view'] == 'home'"
tile 1; want "another app" "s['view'] == 'app'"
[ "$(call mobile waitFor $DROID)" = false ] && is "s['view'] == 'app' and not s['launching']" && ok "nobody waits while another app is in use" || bad "it took the screen (state: $(state))"
switcher_; t swipe 540 1100 540 300 150; home_; want "home" "s['view'] == 'home'"

fi

if part system; then
echo "── moving things on home ──"
still; carry 134 $DOCK "$(cx 0)" "$(cy 2)"; want "an app is carried out of the dock" "s['view'] == 'home' and s['sheet'] == ''"; felt "picked up and put down" "16 55,10 40"; shot moved
t tap "$(cx 0)" "$(cy 2)"; want "and opens from where it was put" "s['view'] == 'app' and s['front'] == 'Alpha'"
home_; want "home" "s['view'] == 'home'"
carry "$(cx 3)" "$(cy 0)" "$(cx 0)" "$(cy 2)"; t tap "$(cx 0)" "$(cy 2)"; want "one put on another makes a folder" "s['sheet'] == 'folder'"; sleep 0.5; shot folder
t tap 170 $((2400 - NAV - $(u 16) - $(u 56))); want "which opens its apps" "s['view'] == 'app' and s['front'] == 'Alpha'"
home_; want "home" "s['view'] == 'home'"
carry "$(cx 0)" "$(cy 2)" 134 $DOCK; t tap 134 $DOCK; want "a folder may stand in the dock" "s['sheet'] == 'folder'"
back_; want "back closes it" "s['sheet'] == ''"
carry 134 $DOCK "$(cx 0)" "$(cy 0)"; t tap "$(cx 0)" "$(cy 0)"; want "and be taken out again" "s['sheet'] == 'folder'"; back_; want "closed" "s['sheet'] == ''"

echo "── the shade ──"
t swipe 540 900 540 1700 200; want "down from home: quick settings" "s['shade'] == 1"; shot shade
t swipe 540 $EDGE 540 1700 150; want "the pill closes it" "s['shade'] == 0 and s['view'] == 'home'"
t swipe 150 1800 150 2080 90; want "a short flick is enough, on an icon too" "s['shade'] == 1"
t swipe 155 $((2400 - $(u 67))) 155 1500 150; want "and up from one of its switches" "s['shade'] == 0 and s['view'] == 'home' and not s['dnd']"
tile 1; want "an app in front" "s['view'] == 'app'"
t swipe 300 20 300 1200 200; want "down from the status bar, over the app" "s['shade'] == 1 and s['view'] == 'app'"
# With no torch "Do not disturb" is the first of the round switches, 34 from the bottom.
dnd=$((2400 - $(u 67)))
t tap 155 $dnd; want "a tile is a switch" "s['dnd']"
t tap 155 $dnd; want "both ways" "not s['dnd']"
t swipe 900 $dnd 250 $dnd 120; sleep 0.5; t tap 155 $dnd; sleep 0.3; want "a swipe along them brings the next four" "s['shade'] == 1 and not s['dnd']"
t swipe 250 $dnd 900 $dnd 120; sleep 0.5; t tap 155 $dnd; want "and the first four back" "s['shade'] == 1 and s['dnd']"
t tap 155 $dnd; want "off again" "not s['dnd']"
t swipe 540 2280 540 1200 200; want "its lower edge pushes it up, and the app is there" "s['shade'] == 0 and s['view'] == 'app' and not s['stage']"
home_; want "home" "s['view'] == 'home'"
if command -v gdbus >/dev/null; then
    gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications \
        --method org.freedesktop.Notifications.Notify "Beta" 0 "" "Hello" "From an app" "[]" "{}" 8000 >/dev/null 2>&1
    want "a notification arrives" "s['notifications'] == 1"; sleep 0.4; shot toast
    t tap 540 $((BAR + 90)); want "tapped, it opens its app" "s['view'] == 'app' and s['notifications'] == 0"
    home_; want "home" "s['view'] == 'home'"
    # tell <app> <summary> <urgency> [ms]
    tell() { gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications \
        --method org.freedesktop.Notifications.Notify "$1" 0 "" "$2" "Its text" "[]" "{'urgency': <byte $3>}" "${4:-8000}" >/dev/null 2>&1; }
    gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications \
        --method org.freedesktop.Notifications.Notify "Alpha" 0 "" "May I?" "It waits" "['yes', 'Allow once', 'no', 'Not now']" "{'x-rime-asks': <true>}" 8000 >/dev/null 2>&1
    tell Gamma News 1; want "a question and some news" "s['notifications'] == 2 and s['cards'] == 2"
    t swipe 540 900 540 1700 200; want "the shade" "s['shade'] == 1"; sleep 0.3; shot asks
    t tap "$(u 355)" "$(u 361)"; want "what waits for an answer is not cleared with the rest" "s['notifications'] == 1"
    t tap 300 "$(u 217)"; want "it goes with its answer" "s['notifications'] == 0"
    back_; want "home" "s['view'] == 'home' and s['shade'] == 0"
    tell Gamma One 1; tell Beta One 1; tell Beta Two 1; tell Beta Three 1; tell Alpha Hush 0
    want "one card an app, the quiet ones apart" "s['notifications'] == 5 and s['cards'] == 2 and s['quiet'] == 1"
    t swipe 540 900 540 1700 200; want "the shade" "s['shade'] == 1"; shot notes
    # The first card stands 128 down; what clears them all is under the last.
    card=$(u 165); clear="$(u 355) $(u 226)"
    t swipe 300 $card 900 $card 150; want "thrown sideways, an app's card takes all of its own" "s['notifications'] == 2 and s['cards'] == 1"
    t tap $clear; want "Clear takes the rest" "s['notifications'] == 0"
    back_; want "home" "s['view'] == 'home' and s['shade'] == 0"
    echo "── an answer in the card ──"
    gdbus monitor --session --dest org.freedesktop.Notifications >"$W/replied.log" 2>&1 & said_=$!
    gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications \
        --method org.freedesktop.Notifications.Notify "Beta" 0 "" "Sam" "Are you there?" "['inline-reply', 'Reply', 'read', 'Mark as read']" "{'x-kde-reply-placeholder-text': <'Reply to Sam'>}" 8000 >/dev/null 2>&1
    want "a message" "s['notifications'] == 1"; sleep 0.3
    t swipe 540 $((BAR + 60)) 540 $((BAR + 400)) 150; want "pulled down, it is open in the shade" "s['shade'] == 1"; sleep 0.3; shot reply1
    t tap 300 "$(u 217)"; want "Reply brings the keyboard" "s['keyboard'] and s['shade'] == 1"; sleep 0.3; shot reply2
    typed "yes"; sleep 0.3; shot reply3; key enter
    until_ 3 grep -q "NotificationReplied.*yes" "$W/replied.log" && ok "Enter sends it to the app" || bad "the reply: $(tail -3 "$W/replied.log")"
    want "and the keyboard goes, the shade stays" "not s['keyboard'] and s['shade'] == 1"; shot reply4
    kill "$said_"
    back_; want "home" "s['view'] == 'home' and s['shade'] == 0"
    tile 1; want "an app" "s['view'] == 'app'"; front "in front" Beta
    call idle screenOff; want "the screen off" "s['screen'] == 'off'"; front "and none is, with nobody to see it" ""
    call idle wake; want "on" "s['screen'] == 'awake'"; front "in front once more" Beta; home_; want "home" "s['view'] == 'home'"
    call idle screenOff; want "the screen off" "s['screen'] == 'off'"
    tell Gamma News 1; sleep 0.4; is "s['screen'] == 'off'" && ok "an ordinary notification leaves it off" || bad "an ordinary notification lit the screen"
    tell Gamma Call 2 0; want "one that rings turns it on" "s['screen'] == 'awake'"
    until_ 2 grep -q -- '--what=idle' "$W/inhibit.log" && ok "and keeps it on" || bad "nothing holds the screen on"
    t swipe 540 900 540 1700 200; want "the shade" "s['shade'] == 1"
    t tap $clear; want "both cleared" "s['notifications'] == 0"
    until_ 2 eval '! pgrep -f "sh $W/bin/systemd-inhibit|why=Something is ringing" >/dev/null' && ok "and once it is gone nothing holds the screen" || bad "the screen is still held on"
    back_; want "home" "s['view'] == 'home' and s['shade'] == 0"
    echo "── an app that is not opened from here ──"
    # Installed now, and of a fixed size, which labwc takes for a dialog.
    sed 's/Gamma/Delta/g; s/exec/PROBE_FIXED=1 exec/' "$W/bin/Gamma" > "$W/bin/Delta"; chmod +x "$W/bin/Delta"; : > "$W/Delta.log"; at[Delta]=0
    sed 's/Gamma/Delta/g' "$apps/Gamma.desktop" > "$apps/Delta.desktop"
    front "at home none is in front" ""
    until_ 5 eval '[ "$(call mobile open Delta)" = true ]' && ok "an app installed while the shell runs is there" || bad "the new app is not known"
    want "and opened by a command that asks the shell, it is in front" "s['view'] == 'app' and s['front'] == 'Delta'"
    heard "a window of a fixed size fills the screen" Delta "{\"size\":[$(room)]}"; shot fixed
    closed_() { local p; for p in $(pgrep -f mobile-probe-app.qml); do if grep -qz "^PROBE_NAME=Delta$" "/proc/$p/environ" 2>/dev/null && grep -qzF "$W" "/proc/$p/environ"; then kill "$p"; fi; done; }
    closed_; want "closed, home" "s['view'] == 'home' and 'Delta' not in s['apps']"
    # Out of another app as well, which it covers.
    tile 1; want "an app in front" "s['front'] == 'Beta'"
    call mobile open Delta >/dev/null; want "and one opened by a command over it" "s['view'] == 'app' and s['front'] == 'Delta' and not s['launching'] and not s['stage']"
    if [ -n "$frames" ]; then
        # The compositor can't fit a window to an output that is off.
        closed_; want "closed" "'Delta' not in s['apps']"; mark Delta
        call mobile open Delta >/dev/null; wlr-randr --output HEADLESS-1 --off; call idle screenOff
        until_ 8 is "'Delta' in s['apps']"; sleep 1; wlr-randr --output HEADLESS-1 --on --scale 2.5; sleep 0.5; call idle wake
        heard "one that opened while the screen was off fills it afterwards" Delta "{\"size\":[$(room)]}"
        want "and is in front" "s['view'] == 'app' and s['front'] == 'Delta' and s['screen'] == 'awake'"
    fi
    closed_; want "closed, home again" "s['view'] == 'home' and 'Delta' not in s['apps']"
    Delta & until_ 8 is "'Delta' in s['apps']"; sleep 0.8; want "one that starts by itself waits behind home" "s['view'] == 'home' and 'Delta' in s['apps']"; front "and is not in front" ""
    closed_; want "closed" "'Delta' not in s['apps']"
    # The app behind the notification opens it when its button is tapped.
    gdbus monitor --session --dest org.freedesktop.Notifications 2>/dev/null | { grep -m1 -q "ActionInvoked.*'go'" && exec Delta; } & said_=$!
    gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications \
        --method org.freedesktop.Notifications.Notify "Alpha" 0 "" "A link" "Its text" "['go', 'Open link']" "{}" 8000 >/dev/null 2>&1
    want "a notification with a link" "s['notifications'] == 1"
    t swipe 540 900 540 1700 200; want "the shade" "s['shade'] == 1"; sleep 0.3; shot link
    t tap 300 "$(u 217)"; want "the app its button opens comes to the front" "s['view'] == 'app' and s['front'] == 'Delta' and s['shade'] == 0"
    closed_; kill "$said_" 2>/dev/null; want "closed, home" "s['view'] == 'home' and 'Delta' not in s['apps']"; rm "$apps/Delta.desktop"
else echo "  SKIP  notifications: no gdbus"; fi

echo "── the lock ──"
received() { cat "$tree/pam.d/received"; }
tile 1; want "an app, with its field" "s['view'] == 'app'"; t tap 500 $FIELD; want "being typed in" "s['keyboard']"
t swipe 300 20 300 1200 200; want "the shade" "s['shade'] == 1"
t tap 965 $((BAR + $(u 51))); want "the power button's sheet" "s['sheet'] == 'power'"; sleep 0.6; shot power
rows=$((2400 - NAV - $(u 16) - $(u 58) * 5 / 2 - $(u 8)))
mark Beta; t tap 400 "$rows"; want "Lock locks" "s['locked'] and s['secure']"; sleep 0.3; shot lock
t swipe 540 20 540 1200 150; back_; sleep 0.3
want "no gesture leaves it" "s['locked'] and s['secure'] and s['shade'] == 0"
pin "2580>"; sleep 0.8; want "the clock is first: nobody's pocket types a PIN" "s['locked']"
[ -z "$(received)" ] && ok "and PAM is not asked" || bad "PAM got: $(received)"
ask_; shot lockpad
still; pin "1234>"; until_ 3 eval '[ "$(received)" = 1234 ]' && ok "a PIN is handed to PAM as typed" || bad "PAM got: $(received)"
sleep 0.8; shot wrongpin; want "a wrong one stays locked" "s['locked'] and s['secure']"; felt "its digits are felt, and that it was wrong" "8 30,8 30,8 30,8 30,8 30,30 50 70 30 50"
pin "2599<<80>"; want "the right one, corrected on the way, unlocks" "not s['locked'] and not s['secure']"
[ "$(received | tail -1)" = 2580 ] && ok "and PAM saw it corrected" || bad "PAM got: $(received | tail -1)"
want "back in the app that was open" "s['view'] == 'app' and s['apps'][0] == 'Beta'"
if tail -c +$(( ${at[Beta]} + 1 )) "$W/Beta.log" | grep -q 'PROBE Beta {"text"'; then bad "what was typed on the lock reached an app"; else ok "nothing typed on the lock reached the app"; fi

front "it is in front again" Beta
call mobile power; want "the power key locks" "s['locked'] and s['secure']"; front "and none is in front" ""
until_ 3 grep -q 'SetIdleHint b true$' "$W/busctl.log" && ok "and logind hears that the phone is idle" || bad "SetIdleHint: $(cat "$W/busctl.log")"
sleep 0.9; ask_; t tap 540 $((2400 - $(u 62))); sleep 0.4
kl() { local p; p="$(node -e '
const L = require(process.argv[1] + "/src/mobile/osklayout.js"), S = Number(process.argv[2]), px = v => Math.round(v * 1080 / S / 411) * S;
const [want, page = "letters"] = process.argv.slice(3), h = 4 * px(52);
const keys = L.place(page, "text", false, 1080, h), key = keys.find(k => k.label === want) || keys.find(k => k.kind === want);
const top = 2400 - px(38) - px(48) - px(6) - (h + px(8));
console.log(Math.round(key.x + key.width / 2), Math.round(top + key.y + key.height / 2));' "$root" "$SCALE" "$@")"
    # shellcheck disable=SC2086
    t tap $p; sleep 0.04; }
for c in p a s s space shift w o r d page; do kl "$c"; done; kl 1 symbols; shot lockletters; kl enter symbols
want "a password on the letters unlocks" "not s['locked']"
[ "$(received | tail -1)" = "pass Word1" ] && ok "with its space and its capital" || bad "PAM got: $(received | tail -1)"
call lockscreen lock; want "locked again, by logind's way in" "s['secure']"
call lockscreen unlock; sleep 0.3; want "IPC cannot unlock" "s['locked'] and s['secure']"
ask_; t tap 540 $((2400 - $(u 62))); sleep 0.4          # back to the PIN pad
n="$(received | wc -l)"
for _ in 1 2 3 4 5; do pin "0000>"; sleep 0.45; done
[ "$(received | wc -l)" -eq $((n + 5)) ] && ok "five wrong PINs are all asked about" || bad "PAM was asked $(( $(received | wc -l) - n )) times"
pin "2580>"; sleep 0.6; shot lockout
if [ "$(received | wc -l)" -eq $((n + 5)) ] && is "s['locked'] and s['secure']"; then ok "the sixth has to wait: even the right one is not tried"; else bad "the wait after five wrong PINs"; fi

fi

echo "── the log ──"
if grep -E "TypeError|ReferenceError|is not a type|Binding loop|Unable to assign|Cannot (read|assign|call)|src/mobile/.*(WARN|rror)" "$W/qs.log" | grep -v textinput; then bad "QML complaints (above)"; else ok "no QML complaint in the whole run"; fi
[ -z "$(headless_privileged_calls)" ] && ok "no privilege helper was called" || bad "privileged calls: $(headless_privileged_calls)"

if part restart; then
echo "── at compositor scale 1 ──"
is "s['locked']" || { call mobile power; until_ 5 is "s['secure']" || bad "it did not lock"; }
kill "$qs" 2>/dev/null; wait "$qs" 2>/dev/null
# It comes back to other settings: no back from the right, and a held pill does nothing.
python3 - "$HOME/.config/rime-shell/src/user_data/settings.json" <<'PY'
import json, os, sys
p = sys.argv[1]
s = json.load(open(p)) if os.path.exists(p) else {}
s.update(backRight=False, pillHoldMs=0)
json.dump(s, open(p, "w"))
# A home screen as a person writes one: by name, and with an app that is not there.
json.dump({"columns": 4, "rows": 5, "dock": ["Alpha", "beta", "Nowhere", "Never"],
           "items": [{"row": 1, "col": 1, "app": "Gamma"}, {"row": 5, "col": 1, "folder": "Two", "apps": ["Nowhere", "Beta"]}]},
          open(os.path.join(os.path.dirname(p), "mobile-home.json"), "w"))
PY
# A shell killed while it held the lock locks again when it starts.
RIME_LEDS_DIR="$W/leds" WAYLAND_DEBUG=client rime-shell-mobile > "$W/qs2.log" 2>&1 & qs=$!
until_ 20 is "s['ready'] and s['secure']" && ok "a shell killed on the lock comes back locked" || bad "restart while locked (state: $(state))"
until_ 5 eval '[ "$(pgrep -fc "^/bin/sh $W/bin/hypridle")" = 1 ]' && ok "with one idle timer, not the killed shell's as well" || bad "idle timers: $(pgrep -fa "$W/bin/hypridle" | tr '\n' ' ')"
"$rr" --output HEADLESS-1 --scale 1; sleep 1; SCALE=1; read -r BAR NAV <<<"$(u 40 28)"
lit() { t tap "$(u 62)" $((2400 - $(u 172))); until_ 3 grep -qxF -- "-q -c leds -d white:torch set $1" "$W/light.log"; sleep 0.3; }
lit 50% && shot locktorch && lit 0 && is "s['locked']" && ok "the torch goes on and off on the lock" || bad "the lock's torch: $(cat "$W/light.log")"
: > "$W/light.log"; ask_
pin "2580>"; want "unlocked, at scale 1" "not s['locked']"
sleep 0.5; shot scale1
mark Gamma; t tap "$(cx 0)" "$(cy 4)"; want "an app is where the layout's file puts it, the top row" "s['view'] == 'app' and s['apps'][0] == 'Gamma'"
if until_ 3 said Gamma '{"size":[1080,'; then ok "the app is laid out at scale 1"; else bad "the app's size at scale 1"; fi
t tap 500 $((BAR + 270)); want "its field brings the keyboard" "s['keyboard']"
typed "ok"; heard "which types" Gamma '{"text":"ok"}'; shot scale1keyboard
key space; typed "wnat"; offer 1; heard "in a field that was empty a word is put right as well" Gamma '{"text":"ok what "}'
typed "his"; t tap 170 500; sleep 0.5; t tap 540 $((2400 - NAV - 4 * $(u 52) - $(u 36))); sleep 0.4
if said Gamma '{"text":"ok what his"}' && ! said Gamma '{"text":"ok what his ' && ! said Gamma '{"text":"his '; then ok "with the cursor put elsewhere, no word is changed"; else bad "a word was changed after the cursor moved"; fi
back_; want "back from the left puts the keyboard away" "not s['keyboard']"
mark Gamma; back_ 1075 700; sleep 0.3
if said Gamma '{"alt":'; then bad "back from the right, though it is switched off"; else ok "back from the right is switched off"; fi
mark Gamma; back_; heard "and from the left is not, with the key its package lists" Gamma '{"escape":true}'
t hold 540 $EDGE 700; want "a held pill does nothing when it is switched off" "s['shade'] == 0 and s['view'] == 'app'"
home_; want "and the pill goes home" "s['view'] == 'home'"
n=$(grep -c "Configuration Loaded" "$W/qs2.log"); echo "// changed" >> "$tree/src/mobile/AppTile.qml"
if until_ 10 eval '[ "$(grep -c "Configuration Loaded" "$W/qs2.log")" -gt "$n" ]' && until_ 10 is "s['ready']" && is "not s['locked']"; then ok "a reload of an unlocked shell does not lock it"; else bad "after a reload (state: $(state))"; fi
until_ 10 is "s['keyboardReady']"; sleep 0.5

echo "── nothing moves, nothing is drawn ──"
# Every frame the shell puts up is a wl_surface.commit in its own protocol log.
frames() { grep -cE 'wl_surface[@#][0-9]+\.commit' "$W/qs2.log"; }
still() { local a b
    sleep 1.5; a=$(date +%-S); [ "$a" -lt 56 ] || sleep $((61 - a))      # the clock has its minute
    a=$(frames); sleep 2.5; b=$(frames)
    if [ "$a" -gt 0 ] && [ "$a" -eq "$b" ]; then ok "$1"; else bad "$1: $((b - a)) frames in 2.5 s, of $a"; fi; }
still "home"
tile 0; want "an app" "s['view'] == 'app'"; still "an app in front"
t swipe 300 20 300 1200 200; want "the shade" "s['shade'] == 1"; still "the shade"
is "not s['brightness']" && ok "the torch is not the screen's brightness" || bad "a brightness slider that drives the torch"
[ ! -s "$W/light.log" ] && ok "and nothing has lit it" || bad "the torch was written: $(cat "$W/light.log")"
t tap "$(u 47)" $((2400 - $(u 97))); until_ 3 grep -qxF -- "-q -c leds -d white:torch set 50%" "$W/light.log" && ok "its own tile does" || bad "the torch's tile: $(cat "$W/light.log")"
sleep 0.3; t tap "$(u 47)" $((2400 - $(u 97))); until_ 3 grep -qxF -- "-q -c leds -d white:torch set 0" "$W/light.log" && ok "and puts it out" || bad "the torch stays on"
back_; want "closed" "s['shade'] == 0"; home_; want "home" "s['view'] == 'home'"
# A finger that comes down just as the stage goes is not lost with it.
gone=0; for _ in 1 2 3 4 5 6 7 8; do
    tile 0; until_ 4 is "s['view'] == 'app' and not s['moving']"; sleep 0.4
    t swipe 300 20 300 1200 120; until_ 4 is "s['shade'] == 1 and not s['moving']"; sleep 0.1
    python3 "$here/lib/touch-at-hide.py" "$W/qs2.log" "$W/touch" "$EDGE" & finger=$!
    sleep 0.2; back_; wait $finger || bad "the stage did not go"
    until_ 2 is "s['view'] == 'home' and not s['moving']" || { gone=$((gone + 1)); call mobile home >/dev/null; sleep 0.8; }
done
[ $gone = 0 ] && ok "home at the very moment the shade has closed, eight times over" || bad "$gone of 8 swipes home lost as the shade closed"
search_; want "Search" "s['drawer'] == 1 and s['keyboard']"; still "the drawer, with its cursor in Search"
call mobile power; want "locked" "s['locked'] and s['secure']"; still "the lock's clock"
ask_; still "the PIN pad"

echo "── buttons instead of swipes ──"
SCALE=2.5; read -r BAR NAV <<<"$(u 40 28)"      # the shell set its own scale as it reloaded
pin "2580>"; want "unlocked" "not s['locked']"
call phonesettings open touch >/dev/null; want "Settings, at touch" "s['front'] == 'org.rimeos.Settings'"; sleep 0.8
call phonesettings where Buttons >/dev/null; sleep 0.2; read -r x y <<<"$(call phonesettings where Buttons)"
mark Gamma; t tap $((x * 5 / 2)) $((y * 5 / 2 + BAR)); sleep 0.6
read -r NAV <<<"$(u 68)"
# nav <0 back, 1 home, 2 apps, 3 controls, 4 keys>
nav() { t tap $(( 130 + 205 * $1 )) $((2400 - NAV / 2)); }
nav 1; want "Home" "s['view'] == 'home'"; still "home, with its buttons"; shot buttonshome
t tap 954 $((DOCK - NAV + $(u 28))); want "the circle in the dock is all the apps, with no keyboard" "s['drawer'] == 1 and not s['keyboard']"
nav 0; want "Back closes them" "s['drawer'] == 0"
mark Gamma; t tap "$(cx 0)" $(( $(cy 4) - NAV + $(u 28) )); want "an app" "s['front'] == 'Gamma'"
want "its field still has the keyboard" "s['keyboard']"; mark Gamma; nav 4; want "Keys puts it away" "not s['keyboard']"
heard "the app has the space above the buttons" Gamma "{\"size\":[$(room 40)]}"
nav 4; want "and brings it" "s['keyboard']"; nav 0; want "Back puts it away first" "not s['keyboard']"
mark Gamma; nav 0; heard "Back is the app's own key" Gamma '{"escape":true}'
back_; sleep 0.3; [ "$(grep -c 'PROBE Gamma {"escape":true}' <(tail -c +$(( ${at[Gamma]} + 1 )) "$W/Gamma.log"))" -eq 1 ] && ok "the edge is the app's again" || bad "the edge still goes back"
t swipe 540 $((2400 - NAV / 2)) 540 1300 120; want "a swipe up from the buttons does nothing" "s['front'] == 'Gamma'"
nav 3; want "Controls" "s['shade'] == 1"; shot buttonsshade; nav 3; want "and away" "s['shade'] == 0"
nav 2; want "Apps is the switcher" "s['view'] == 'switcher'"; sleep 0.4; shot buttonsapps
[ -n "$(find "$XDG_RUNTIME_DIR/rime-shell" -name 'card-*.ppm' -size +0 2>/dev/null)" ] && ok "with the app's picture" || bad "no picture of the app left by a button"
t tap 126 $((2400 - NAV - $(u 52))); want "the arrow goes to an older card" "s['index'] == 1"
nav 2; want "and Apps opens the one in the middle" "s['view'] == 'app' and s['front'] != 'Gamma'"
nav 1; want "home again" "s['view'] == 'home'"; sleep 0.4
t tap 954 $((DOCK - NAV + $(u 28))); want "all the apps" "s['drawer'] == 1"; t tap 392 $((BAR + $(u 260))); want "the second of them" "s['front'] == 'Beta'"; sleep 0.5
# With the keyboard up the buttons stay, over a film too, and its field may have
# been left in use by an earlier part.
t tap 500 $FIELD; until_ 3 is "s['keyboard']"; nav 4; want "Keys, before the film" "not s['keyboard']"; sleep 0.3
mark Beta; t tap 950 1080; heard "a film has the whole screen" Beta '{"size":[432,960]}'; want "as the shell sees" "s['film']"; sleep 0.3; shot buttonsfilm
nav 1; sleep 0.4; want "where the buttons were, a touch is the film's" "s['film']"
t tap 540 $EDGE; sleep 0.4; shot buttonspeek; nav 1; want "a tap on the pill brings them, and Home leaves it" "s['view'] == 'home'"
until_ 3 grep -q '"navButtons":true' "$HOME/.config/rime-shell/src/user_data/settings.json" && ok "it is kept" || bad "the choice was not saved"
fi

echo
echo "run-mobile-shell-test: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
