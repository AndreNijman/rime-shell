#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-health-app-test.sh: the phone's Health app (app-health.qml), driven by a
#  finger, over readings as rime-watch and rime-remoted leave them on disk
#  (tests/health-readings.py).
#
#    * the two feeds become one day, and a batch the watch sent twice one batch
#    * a tap on the strip shows that day; back returns to today
#    * a day with nothing in it says so, and so does a phone with no readings
#    * a reading that arrives shows by itself, and only while somebody looks
#
#  SHOTS=<dir> keeps a picture of every screen. RIME_TOUCH_SHIM as in
#  run-mobile-shell-test.sh.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 node wtype

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

if node "$here/health-app-logic-test.js"; then ok "its words and numbers"; else bad "its words and numbers"; fi

real_labwc="$(command -v labwc)"
headless_begin
W="$HEADLESS_W"
pids=()
cleanup() { quickshell kill -p "$root/app-health.qml" >/dev/null 2>&1; [ ${#pids[@]} -gt 0 ] && kill "${pids[@]}" 2>/dev/null; headless_cleanup; }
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
mkfifo "$W/touch"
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
# Somewhere it is midday. The readings are of the first minutes of today, and just
# after midnight they are news ("60 bpm now") and not yet the day's average.
export TZ="Noon$(( 10#$(date -u +%H) - 12 ))"
export LC_ALL=C.UTF-8 RIME_SHELL_DIR="$root" XDG_DATA_DIRS="$W/none"
printf '{"items":[{"row":5,"col":4,"app":"org.rimeos.Health"}]}' > "$HOME/.config/rime-shell/src/user_data/mobile-home.json"
mkdir -p "$XDG_DATA_HOME/applications" "$XDG_DATA_HOME/icons/hicolor/scalable/apps"
cp "$root/dots-extra/health-app/org.rimeos.Health.svg" "$XDG_DATA_HOME/icons/hicolor/scalable/apps/"
cp "$root/dots-extra/health-app/org.rimeos.Health.desktop" "$XDG_DATA_HOME/applications/"
printf '#!/bin/sh\nexec "%s/bin/rime-health-app" >> "%s/app.log" 2>&1\n' "$root" "$W" > "$W/bin/rime-health-app"; chmod +x "$W/bin/rime-health-app"

headless_start labwc 1080x2400 || exit 0
rr="$(headless_real_wlr_randr)"
ln -sf "$rr" "$W/bin/wlr-randr"
"$rr" --output HEADLESS-1 --scale 2.5

python3 -W ignore "$here/health-readings.py"
"$root/bin/rime-shell-mobile" > "$W/qs.log" 2>&1 & pids+=($!)

# ── talking to it ────────────────────────────────────────────────────────────
t()     { python3 "$here/lib/vtouch.py" "$W/touch" 1080x2400 "$@"; }
health() { "$root/bin/rime-health-app" ipc call health "$@" 2>/dev/null; }
phone() { "$root/bin/rime-shell-mobile" ipc call "$@" 2>/dev/null; }
is_()   { python3 -c 'import json,sys
try: s = json.load(sys.stdin)
except ValueError: sys.exit(1)
sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
app()   { health status | is_ "$1"; }
shell() { phone mobile status | is_ "$1"; }
until_() {
    local end=$(( $(date +%s%N) + $1 * 1000000000 )); shift
    until "$@"; do [ "$(date +%s%N)" -lt "$end" ] || return 1; sleep 0.05; done
}
want()  { if until_ 5 app "$2"; then ok "$1"; else bad "$1 (state: $(health status))"; fi; }
shot()  { [ -n "${SHOTS:-}" ] && command -v grim >/dev/null && { mkdir -p "$SHOTS"; sleep 0.4; PATH="${PATH#"$W/bin:"}" grim "$SHOTS/$1.png"; }; return 0; }

# The shell's unit is 1/411 of the width. The app lies under a status bar of 40.
BAR="$(python3 -c 'print(round(40 * 432 / 411) * 2.5)')"
place() { health where "$1" | python3 -c 'import json,sys
p = json.load(sys.stdin)
if not p: sys.exit(1)
print(p[0] * 2.5, p[1] * 2.5 + float(sys.argv[1]))' "$BAR"; }
there() { place "$1" > "$W/place" 2>/dev/null; }
tap()   { until_ 5 there "$1" || { bad "\"$1\" is not on the screen"; return; }
          local x y; read -r x y < "$W/place"; t tap "$x" "$y"; sleep 0.25; }

kept="$XDG_DATA_HOME/rime/health"
today="$(date +%F)"
name() { date -d "$today -$1 day" '+%A %-d %B'; }
seen() { if until_ 5 there "$1"; then ok "$2"; else bad "$2 (\"$1\" is not on the screen)"; fi; }
start() { t tap 930 1851; until_ 10 app "s['size'][0] > 0" && until_ 5 shell "s['front'] == 'org.rimeos.Health' and not s['moving']" || { bad "the app did not open: $(phone mobile status)"; exit 1; }; sleep 0.5; }

until_ 20 shell "s['ready']" || { bad "the shell is not ready"; tail -20 "$W/qs.log"; exit 1; }
sleep 1.5; start
want "it opens on today, with a month to go back through" "s['day'] == '$today' and s['days'] == 30 and s['nights'] == 1"
seen "Steps, 9,000 steps, 6.0 km, 2,210 kcal" "the watch's steps, ahead of the Android phone's, and the repeated batch once"
seen "Heart rate, 71 bpm, Average, from 44 to 162" "one heart rate out of both"
shot today
t swipe 540 1500 540 500 250; sleep 0.8; shot today-lower
seen "Weight, 70.4 kg, 15.2% body fat" "the rest is a swipe away"
for _ in 1 2; do t swipe 540 700 540 1900 250; sleep 0.6; done
tap "Yesterday, 5,731 steps"; want "a tap shows another day" "s['day'] == '$(date -d "$today -1 day" +%F)'"; shot yesterday
tap "$(name 3), no steps"; for n in Steps Sleep "Heart rate"; do there "$n, No readings" || bad "$n does not say it has no readings"; done; seen "Steps, No readings" "a day not worn says so"; shot nothing-that-day
wtype -s 150 -M alt -k Left; want "back returns to today" "s['day'] == '$today'"
tap Sharing; want "the other tab is who else gets them" "s['page'] == 'sharing'"
seen "See readings on a computer, Pair one with this phone" "a computer can be added from there"; shot sharing
tap Today; want "and back" "s['page'] == 'today' and s['day'] == '$today'"

echo "── readings that arrive ──"
quickshell kill -p "$root/app-health.qml" >/dev/null; until_ 5 shell "s['view'] == 'home' and not s['moving']"; sleep 0.5
rm -r "$kept"; python3 -W ignore "$here/health-readings.py" watch; start
seen "Steps, 9,000 steps" "a watch alone is enough"
want "its night has no stages, and is still a night" "s['nights'] == 1"; shot watch-only
quickshell kill -p "$root/app-health.qml" >/dev/null; until_ 5 shell "s['view'] == 'home' and not s['moving']"; sleep 0.5
rm -r "$kept"; start
want "a phone with no readings says where they come from" "s['nothing']"; shot none
python3 -W ignore "$here/health-readings.py"
if until_ 70 app "not s['nothing']"; then ok "what arrives shows by itself"; else bad "nothing showed"; fi

cat "$W/qs.log" "$W/app.log" | sed 's/\x1b\[[0-9;]*m//g' | grep -E "TypeError|ReferenceError|Cannot read propert|Unable to assign|is not a type|scene: @src.(apps|mobile)" && bad "script errors" || ok "no script errors"

[ -n "${SHOTS:-}" ] && cp "$W/app.log" "$W/qs.log" "$SHOTS/"
echo "run-health-app-test: passed=$pass failed=$fail"
[ "$fail" = 0 ]
