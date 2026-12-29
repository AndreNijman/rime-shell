#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-desk-apps-test.sh: Clock and Health on a desktop, with a mouse and a
#  keyboard: ordinary windows under a headless labwc, no Rime Shell running.
#
#    * wide: alarms, timers and the stopwatch side by side; Health's cards in
#      columns, with charts of the day
#    * narrow: what the phone shows
#    * everything the mouse does, the keyboard does
#    * what another machine sent of its watch, and that it is asked for more
#
#  The phone's own layouts are run-clock-app-test.sh and run-health-app-test.sh.
#  SHOTS=<dir> keeps a picture of every screen.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 wtype

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

real_labwc="$(command -v labwc)"
headless_begin
W="$HEADLESS_W"
pids=()
cleanup() { for a in clock health; do quickshell kill -p "$root/app-$a.qml" >/dev/null 2>&1; done
            [ ${#pids[@]} -gt 0 ] && kill "${pids[@]}" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM

# A window fills the screen, so that a place in it is a place on the screen.
mkdir "$W/labwc"
cat > "$W/labwc/rc.xml" <<'XML'
<labwc_config><core><decoration>client</decoration></core>
<windowRules><windowRule identifier="org.rimeos.*" serverDecoration="no"><action name="Maximize"/></windowRule></windowRules></labwc_config>
XML
printf '#!/bin/sh\nexec "%s" -C "%s/labwc" "$@"\n' "$real_labwc" "$W" > "$W/bin/labwc"
printf '#!/bin/sh\necho "$*" >> "%s/rime.asked"\n' "$W" > "$W/bin/rime"
chmod +x "$W/bin/"*; : > "$W/rime.asked"
headless_rime_palette dark
export LC_ALL=C.UTF-8 RIME_SHELL_DIR="$root"
unset RIME_PHONE RIME_DESK
headless_start labwc 1920x1080 || exit 0
rr="$(headless_real_wlr_randr)"
size=1920x1080
resize() { "$rr" --output HEADLESS-1 --custom-mode "$1"; size="$1"; }

mkfifo "$W/say"; : > "$W/asked"
python3 "$here/clock-fake.py" "$XDG_RUNTIME_DIR/rime-clock.sock" "$W/asked" <> "$W/say" 2> "$W/fake.log" & pids+=($!)

which=clock
call()  { "$root/bin/rime-$which-app" ipc call "$which" "$@" 2>/dev/null; }
is_()   { python3 -c 'import json,sys
try: s = json.load(sys.stdin)
except ValueError: sys.exit(1)
sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
app()   { call status | is_ "$1"; }
until_() {
    local end=$(( $(date +%s%N) + $1 * 1000000000 )); shift
    until "$@"; do [ "$(date +%s%N)" -lt "$end" ] || return 1; sleep 0.05; done
}
want()  { if until_ 5 app "$2"; then ok "$1"; else bad "$1 (state: $(call status))"; fi; }
mark=0
fresh() { mark=$(wc -l < "$W/asked"); }
got()   { tail -n +$((mark + 1)) "$W/asked" | python3 -c 'import json,sys
sys.exit(0 if any(eval(sys.argv[1], {"v": v}) for v in map(json.loads, sys.stdin)) else 1)' "$1"; }
asked() { if until_ 4 got "$2"; then ok "$1"; else bad "$1 (asked: $(tail -n +$((mark + 1)) "$W/asked" | tail -5 | tr '\n' ' '))"; fi; }
place() { call where "$1" | python3 -c 'import json,sys
p = json.load(sys.stdin)
if not p: sys.exit(1)
print(round(p[0]), round(p[1]))'; }
there() { place "$1" > "$W/place" 2>/dev/null; }
seen()  { if until_ 5 there "$1"; then ok "$2"; else bad "$2 (\"$1\" is not on the screen)"; fi; }
mouse() { python3 "$here/lib/vpointer.py" "${size%x*}" "${size#*x}" "$@"; }
# Nothing is clicked while it still makes its way to its place, as after a window has changed its size.
rests() { there "$1" && cp "$W/place" "$W/place.was" && sleep 0.05 && there "$1" && cmp -s "$W/place" "$W/place.was"; }
click() { until_ 5 rests "$1" || { bad "\"$1\" is not on the screen"; return; }
          local x y; read -r x y < "$W/place"; mouse click "$x" "$y"; sleep 0.25; }
key()   { wtype -s 120 "$@"; sleep 0.15; }
shot()  { [ -n "${SHOTS:-}" ] && command -v grim >/dev/null && { mkdir -p "$SHOTS"; sleep 0.4; PATH="${PATH#"$W/bin:"}" grim "$SHOTS/desk-$1.png"; }; return 0; }
open()  { which="$1"; "$root/bin/rime-$1-app" >> "$W/app.log" 2>&1 & pids+=($!)
          until_ 20 app "s['size'][0] == ${size%x*}" || { bad "$1 did not open (state: $(call status))"; tail -20 "$W/app.log"; exit 1; }; sleep 0.5; }

echo "── Clock ──"
open clock
want "a wide window has all three side by side" "s['wide'] and s['available']"
for n in Alarms Timers Stopwatch; do there "$n" || bad "no $n"; done
shot clock-empty
click "Add an alarm"; want "a new alarm" "s['editing'] == 'alarm'"
key 6; key 4; key 5 2>/dev/null; key -k Escape; want "Escape leaves it, and nothing is made" "s['editing'] == '' and s['alarms'] == []"
key -M ctrl -k n; want "Ctrl+N makes one too" "s['editing'] == 'alarm'"
key 6; key -k Tab; key 4; key 5; shot clock-alarm
key -k Tab; key -k space; key -k Tab; key -k Tab; key -k Tab; key -k Tab; key -k Tab; key -k Tab; key -k Tab; key School
fresh; key -k Return
asked "typed from start to end: the time, a day and a name" "v['t'] == 'alarm' and v['hour'] == 6 and v['minute'] == 45 and v['days'] == 1 and v['label'] == 'School'"
fresh; click "06:45  School"; asked "its switch, with the mouse" "v == {'t': 'on', 'id': 'p1', 'on': False}"
click "Add a timer"; want "a new timer" "s['editing'] == 'timer'"; shot clock-timer
fresh; click "Start 10 min"; asked "one click starts it" "v['t'] == 'timer' and v['length'] == 600000"
want "it counts down where it can be seen" "s['ticking']"
click Start; sleep 1.2; click Lap; sleep 0.4; click Lap; shot clock
resize 480x900; want "a narrow window is the phone's" "not s['wide'] and s['size'] == [480, 900]"; shot clock-narrow
click Timers; want "with its pages" "s['page'] == 'timers'"
resize 1920x1080; want "and wide again" "s['wide']"
quickshell kill -p "$root/app-clock.qml" >/dev/null

echo "── Health ──"
open health
want "a computer with no readings says where they come from" "s['nothing'] and s['wide']"; shot health-none
python3 -W ignore "$here/health-readings.py" peer
quickshell kill -p "$root/app-health.qml" >/dev/null; sleep 0.5; open health
want "what the other machine sent is here, and the watch" "not s['nothing'] and s['watch']['battery'] == 81"
seen "Galaxy Watch Ultra, 81%. Heard from 3 min ago" "how the watch is, and when that was"
if until_ 5 grep -qx 'remote computers ping 0123456789abcdef' "$W/rime.asked"; then ok "the other machine is asked for what is new"; else bad "nobody was asked"; fi
key -k Left; want "an arrow goes back a day" "s['day'] == '$(date -d "$(date +%F) -1 day" +%F)'"
seen "Steps, 11,700" "its steps"; shot health
until_ 5 there "Across the day" && { read -r x y < "$W/place"; mouse move "$x" "$y"; sleep 0.4; }
if call where "Across the day" | grep -q null; then bad "no chart"; else ok "a chart of the day"; fi
shot health-hover
python3 -W ignore "$here/health-readings.py"
quickshell kill -p "$root/app-health.qml" >/dev/null; sleep 0.5; open health
click "$(date -d "$(date +%F) -2 day" '+%A %-d %B'), 8,462 steps"
want "a day in the month is a click" "s['day'] == '$(date -d "$(date +%F) -2 day" +%F)'"; shot health-month
click "The day after"; want "and the next one" "s['day'] == '$(date -d "$(date +%F) -1 day" +%F)'"; shot health-both
resize 480x900; want "a narrow window is the phone's" "not s['wide']"; shot health-narrow

sed 's/\x1b\[[0-9;]*m//g' "$W/app.log" | grep -E "TypeError|ReferenceError|Cannot read propert|Unable to assign|is not a type|scene: @src.(apps|mobile)|Binding loop" && bad "script errors" || ok "no script errors"
[ -n "${SHOTS:-}" ] && cp "$W/app.log" "$SHOTS/desk-app.log"
echo "run-desk-apps-test: passed=$pass failed=$fail"
[ "$fail" = 0 ]
