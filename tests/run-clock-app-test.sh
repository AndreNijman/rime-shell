#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-clock-app-test.sh: the phone's Clock app (app-clock.qml) and what the
#  phone shows while something rings, driven by a finger.
#
#  The phone's own shell and the app under a headless labwc at 1080x2400, with
#  the touchscreen of tests/mobile-touch-shim.c and no pointer.
#  tests/clock-fake.py stands in for rime-clock and writes down every request,
#  which is what this asserts. rime-os tests rime-clock itself.
#
#    * an alarm made by turning its digits, on chosen days; named; changed; off;
#      deleted
#    * a timer from one tap, paused and removed; its seconds stop being counted
#      when nobody can see them
#    * the stopwatch goes on with the app closed
#    * back, as the shell's side swipe sends it
#    * ringing: a card over the app, and on the lock, where Snooze and Stop work
#      and the phone stays locked; no notification on top of it
#
#  SHOTS=<dir> keeps a picture of every screen. RIME_TOUCH_SHIM as in
#  run-mobile-shell-test.sh.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 node wtype notify-send

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

if node "$here/clock-app-logic-test.js"; then ok "its words and numbers"; else bad "its words and numbers"; fi

real_labwc="$(command -v labwc)"
headless_begin
W="$HEADLESS_W"
pids=()
cleanup() { quickshell kill -p "$root/app-clock.qml" >/dev/null 2>&1; [ ${#pids[@]} -gt 0 ] && kill "${pids[@]}" 2>/dev/null; headless_cleanup; }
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
sed -i 's/mapToOutput="DSI-1"/mapToOutput="HEADLESS-1"/' "$W/labwc/rc.xml"
export RIME_TOUCH_FIFO="$W/touch"
cat > "$W/bin/labwc" <<LAB
#!/bin/sh
export LD_PRELOAD="$shim"
exec "$real_labwc" -C "$W/labwc" "\$@"
LAB
printf '#!/bin/sh\nexec sleep 45\n' > "$W/bin/systemd-inhibit"
for c in wlopm busctl; do printf '#!/bin/sh\n' > "$W/bin/$c"; done
chmod +x "$W/bin/"*

# As a new phone is: Rime's own picture. MODE=light is by day.
headless_rime_palette "${MODE:-dark}"
printf '{"currentWall":"%s","mode":"%s"}' "$root/src/mobile/wallpaper.jpg" "${MODE:-dark}" > "$HOME/.config/rime-shell/src/user_data/wallpaper.json"
export LC_ALL=C.UTF-8 RIME_SHELL_DIR="$root" XDG_DATA_DIRS="$W/none"
# Home puts Clock in its dock by itself.
mkdir -p "$XDG_DATA_HOME/applications" "$XDG_DATA_HOME/icons/hicolor/scalable/apps"
cp "$root/dots-extra/clock-app/org.rimeos.Clock.svg" "$XDG_DATA_HOME/icons/hicolor/scalable/apps/"
cp "$root/dots-extra/clock-app/org.rimeos.Clock.desktop" "$XDG_DATA_HOME/applications/"
printf '#!/bin/sh\nexec "%s/bin/rime-clock-app" >> "%s/app.log" 2>&1\n' "$root" "$W" > "$W/bin/rime-clock-app"; chmod +x "$W/bin/rime-clock-app"

headless_start labwc 1080x2400 || exit 0
rr="$(headless_real_wlr_randr)"
ln -sf "$rr" "$W/bin/wlr-randr"
"$rr" --output HEADLESS-1 --scale 2.5

: > "$W/asked"
python3 "$here/clock-fake.py" "$XDG_RUNTIME_DIR/rime-clock.sock" "$W/asked" <> "$W/say" 2> "$W/fake.log" & pids+=($!)
"$root/bin/rime-shell-mobile" > "$W/qs.log" 2>&1 & pids+=($!)

# ── talking to it ────────────────────────────────────────────────────────────
t()     { python3 "$here/lib/vtouch.py" "$W/touch" 1080x2400 "$@"; }
clock() { "$root/bin/rime-clock-app" ipc call clock "$@" 2>/dev/null; }
phone() { "$root/bin/rime-shell-mobile" ipc call "$@" 2>/dev/null; }
is_()   { python3 -c 'import json,sys
try: s = json.load(sys.stdin)
except ValueError: sys.exit(1)
sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
app()   { clock status | is_ "$1"; }
shell() { phone mobile status | is_ "$1"; }
until_() {
    local end=$(( $(date +%s%N) + $1 * 1000000000 )); shift
    until "$@"; do [ "$(date +%s%N)" -lt "$end" ] || return 1; sleep 0.05; done
}
want()  { if until_ 5 app "$2"; then ok "$1"; else bad "$1 (state: $(clock status))"; fi; }
mark=0
fresh() { mark=$(wc -l < "$W/asked"); }
got()   { tail -n +$((mark + 1)) "$W/asked" | python3 -c 'import json,sys
sys.exit(0 if any(eval(sys.argv[1], {"v": v}) for v in map(json.loads, sys.stdin)) else 1)' "$1"; }
asked() { if until_ 4 got "$2"; then ok "$1"; else bad "$1 (asked: $(tail -n +$((mark + 1)) "$W/asked" | tail -5 | tr '\n' ' '))"; fi; }
shot()  { [ -n "${SHOTS:-}" ] && command -v grim >/dev/null && { mkdir -p "$SHOTS"; sleep 0.4; PATH="${PATH#"$W/bin:"}" grim "$SHOTS/$1.png"; }; return 0; }

# The shell's unit is 1/411 of the width. The app lies under a status bar of 40.
BAR="$(python3 -c 'print(round(40 * 432 / 411) * 2.5)')"
place() { clock where "$1" | python3 -c 'import json,sys
p = json.load(sys.stdin)
if not p: sys.exit(1)
print(p[0] * 2.5, p[1] * 2.5 + float(sys.argv[1]))' "$BAR"; }
there() { place "$1" > "$W/place" 2>/dev/null; }
# Nothing is tapped while its page slides, or while it still makes its way to its place.
rests() { app "not s['moving']" && there "$1" && cp "$W/place" "$W/place.was" && sleep 0.05 && there "$1" && cmp -s "$W/place" "$W/place.was"; }
tap()   { until_ 5 rests "$1" || { bad "\"$1\" is not on the screen"; return; }
          local x y; read -r x y < "$W/place"; t tap "$x" "$y"; sleep 0.25; }
# turn <wheel> <by>: that many rows further, a row at a time
turn()  { local x y i; until_ 5 rests "$1" || { bad "no wheel \"$1\""; return; }; read -r x y < "$W/place"
          for ((i = 0; i < $2; i++)); do t tap "$x" "$(python3 -c "print($y + 88 * 1080 / 411)")"; sleep 0.35; done; }

echo "── alarms ──"
until_ 20 shell "s['ready']" || { bad "the shell is not ready"; tail -20 "$W/qs.log"; exit 1; }
start() { t tap 134 2195; until_ 10 app "s['available']" && until_ 5 shell "s['front'] == 'org.rimeos.Clock' and not s['moving']" || { bad "the app did not open: $(phone mobile status)"; exit 1; }; sleep 0.5; }
sleep 1.5; shot home; start
want "it opens on the alarms, in the space the shell gives it" "s['page'] == 'alarms' and s['size'] == [432, 960 - 42 - 29]"
shot empty
tap "Add an alarm"; want "a new alarm" "s['editing'] == 'alarm'"; shot new-alarm
wtype -s 150 -M alt -k Left; want "back leaves it, and nothing is made" "s['editing'] == '' and s['alarms'] == []"
tap "Add an alarm"; turn "Hour, 07" 1
x=$(place "Minute, 00") && read -r x y <<<"$x" && t swipe "$x" "$y" "$x" "$(python3 -c "print($y - 350)")" 300 150; sleep 0.8
there "Mon, off" && bad "the days are there for an alarm that rings once"
tap Repeat; for d in Wed Thu Fri; do tap "$d, on"; done
shot alarm-set
fresh; tap Save
asked "the wheels and the days make an alarm" "v['t'] == 'alarm' and v['id'] == '' and v['hour'] == 8 and v['minute'] > 0 and v['days'] == 3"
want "it is in the list, and on" "len(s['alarms']) == 1 and s['alarms'][0]['next'] > 0 and s['editing'] == ''"
at="$(clock status | python3 -c 'import json,sys; a = json.load(sys.stdin)["alarms"][0]; print("%02d:%02d" % (a["hour"], a["minute"]))')"
shot alarms
fresh; tap "$at  "; asked "its switch turns it off" "v == {'t': 'on', 'id': 'p1', 'on': False}"
tap "Change the alarm at $at "; want "a tap opens it" "s['editing'] == 'alarm'"
shot change
fresh; tap "Mon, on"; tap Save; asked "a change keeps the alarm it is" "v['t'] == 'alarm' and v['id'] == 'p1' and v['days'] == 2 and v['hour'] == 8"
tap "Add an alarm"; tap Name; sleep 0.8; wtype -s 150 Bins; shot naming; fresh; tap Save; asked "a name, with the keyboard up" "v['label'] == 'Bins' and v['hour'] == 7"
want "a second alarm" "len(s['alarms']) == 2"; shot alarms-two
# The strip under the app has the colour of the page just over it, not of the keyboard that lay there.
strip() { [ "$(for y in 929 950; do grim -s 1 -g "6,$y 1x1" -t ppm - | tail -c 3 | od -An -tu1; done | sort -u | wc -l)" = 1 ]; }
until_ 4 strip && ok "the strip under it goes on in the page's colour once the keyboard has gone" || bad "the strip under it has another colour"
fresh; tap "$at  "; asked "the next one, in its block, goes off" "v == {'t': 'on', 'id': 'p1', 'on': False}"; shot alarm-off
fresh; tap "$at  "; asked "and stays there, so a second tap turns the same one on again" "v == {'t': 'on', 'id': 'p1', 'on': True}"
tap "Change the alarm at 07:00 "; fresh; tap Delete; asked "the second one is deleted" "v == {'t': 'remove', 'id': 'p2'}"
tap "Change the alarm at $at "; fresh; tap Delete; asked "deleted" "v == {'t': 'remove', 'id': 'p1'}"
want "and gone" "s['alarms'] == []"
app "not s['ticking']" && ok "no seconds are counted for alarms" || bad "seconds counted for alarms"

echo "── timers ──"
tap Timers; tap "Add a timer"; shot new-timer
fresh; tap "Start 5 min"; asked "one tap starts a timer" "v == {'t': 'timer', 'length': 300000, 'label': ''}"
want "it counts down" "s['ticking'] and len(s['timers']) == 1"; sleep 1.2; shot timers
tap Alarms; want "but not where nobody sees it" "not s['ticking']"
tap Timers; fresh; tap Pause; asked "paused" "v == {'t': 'on', 'id': 'p3', 'on': False}"
want "a paused timer counts nothing" "not s['ticking']"; shot timer-paused
fresh; tap "Resume"; asked "and on again" "v['t'] == 'on' and v['on']"
tap "Add a timer"; tap "Start 10 min"; want "two at once" "len(s['timers']) == 2"; there "Show the timer 10 min" && ok "the one that ends first is the large one" || bad "the wrong timer is large"; shot timers-two
tap "Show the timer 10 min"; if until_ 4 there "Show the timer 5 min"; then ok "a tap makes the other one large"; else bad "the other timer did not come up"; fi
fresh; tap "Remove this timer"; asked "and its button takes that one away" "v == {'t': 'remove', 'id': 'p4'}"

echo "── the stopwatch ──"
tap Stopwatch; tap Start; want "it counts" "s['ticking']"
tap Lap; sleep 0.3; tap Lap; shot stopwatch
quickshell kill -p "$root/app-clock.qml" >/dev/null; until_ 5 shell "s['view'] == 'home' and not s['moving']"; sleep 0.5; start; tap Stopwatch
want "closed and opened again, it is still going" "s['ticking']"
tap Stop; want "stopped" "not s['ticking']"; shot stopwatch-stopped
tap Reset; tap Timers

echo "── ringing ──"
fresh; echo "ring p3" > "$W/say"
notify-send -u critical -t 0 -h string:x-rime-key:rime-clock "Timer" "5 min"
sleep 1; shot ringing
# The card is 8 above the bar of 28 (12 on the lock): under its foot of 10, "1 more min" is 66 high, and Stop over it 70.
px() { python3 -c "print(2400 - $1 * 1080 / 411)"; }
t tap 540 "$(px 91)"; asked "one more minute, over the app" "v == {'t': 'snooze'}"
sleep 0.5; fresh; echo "ring p3" > "$W/say"; sleep 1
t tap 540 "$(px 169)"; asked "Stop, over the app" "v == {'t': 'stop'}"
phone lockscreen lock; until_ 5 shell "s['secure']" || bad "it did not lock"
sleep 0.6; fresh; echo "ring p3" > "$W/say"; sleep 0.2
t tap 540 "$(px 173)"; sleep 0.5
if got "v['t'] == 'stop'"; then bad "a finger already on its way stopped it"; else ok "a finger already on its way does not stop it"; fi
sleep 0.4; shot ringing-locked
t tap 540 "$(px 173)"; asked "Stop, on the lock" "v == {'t': 'stop'}"
sleep 0.5; if shell "s['locked'] and s['secure']"; then ok "and the phone is still locked"; else bad "stopping an alarm unlocked the phone"; fi
shot locked-after

cat "$W/qs.log" "$W/app.log" | sed 's/\x1b\[[0-9;]*m//g' | grep -E "TypeError|ReferenceError|Cannot read propert|Unable to assign|is not a type|scene: @src.(apps|mobile)" && bad "script errors" || ok "no script errors"

[ -n "${SHOTS:-}" ] && cp "$W/app.log" "$W/qs.log" "$SHOTS/"
echo "run-clock-app-test: passed=$pass failed=$fail"
[ "$fail" = 0 ]
