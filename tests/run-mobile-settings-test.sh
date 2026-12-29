#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-mobile-settings-test.sh — Rime Settings on the phone, by touch
#  (src/mobile/settings/, PhoneScale, PhoneIdle).
#
#  The phone shell under a headless labwc at 1080x2400 and scale 2.5, as in
#  run-mobile-shell-test.sh. Every change is made with a finger; what is
#  asserted is what the other side saw: settings.json, the arguments nmcli,
#  wlr-randr and hypridle were given, what passwd read on its input. Those
#  programs are stand-ins: this says the app asks for the right thing, not that
#  a phone's radio, panel or lock then does it.
#
#  SHOTS=<dir> keeps a picture of every page. RIME_TOUCH_SHIM as over there.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 node wtype

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', wanted '$3')"; fi; }

real_labwc="$(command -v labwc)"
headless_begin
W="$HEADLESS_W"
qs=""; watch=""
cleanup() { [ -n "$qs" ] && kill "$qs" "$watch" 2>/dev/null; headless_cleanup; }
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
mkfifo "$W/touch"; export RIME_TOUCH_FIFO="$W/touch"
mkdir "$W/labwc"; cp "$root/dots-extra/mobile/labwc/rc.xml" "$root/dots-extra/mobile/labwc/environment" "$W/labwc/"

# ── the system it changes ────────────────────────────────────────────────────
stand_in() { rm -f "$W/bin/$1"; cat > "$W/bin/$1"; chmod +x "$W/bin/$1"; }
stand_in labwc <<X
#!/bin/sh
export LD_PRELOAD="$shim"
exec "$real_labwc" -C "$W/labwc" "\$@"
X
stand_in wlr-randr <<X
#!/bin/sh
[ \$# -gt 0 ] && echo "\$*" >> "$W/randr.log"
exit 0
X
stand_in hypridle <<X
#!/bin/sh
echo "\$(grep -o '^ *timeout = [0-9]*' "\$2" | tr -s '\n ' ' ')" >> "$W/idle.log"
exec sleep 600
X
stand_in passwd <<X
#!/bin/sh
read -r a; read -r b; read -r c
[ "\$#" -eq 0 ] || echo "arguments: \$*" >> "$W/passwd.log"
if [ "\$a" = 2580 ]; then echo "\$b/\$c" >> "$W/passwd.log"; exit 0; fi
echo wrong >> "$W/passwd-wrong.log"; echo "passwd: Authentication token manipulation error"; exit 10
X
echo no > "$W/vpn"
stand_in nmcli <<X
#!/bin/sh
case "\$*" in
    monitor) exec sleep 600 ;;
    "radio wwan") echo disabled ;;
    *"connection show") printf 'u1:wireguard:%s:Home NAS\nu2:802-11-wireless:yes:HomeNet\n' "\$(cat "$W/vpn")" ;;
    "connection up u1") echo yes > "$W/vpn"; echo "\$*" >> "$W/nmcli.log" ;;
    *) echo "\$*" >> "$W/nmcli.log" ;;
esac
X
stand_in mmcli <<'X'
#!/bin/sh
echo '{"modem":{"generic":{"state":"registered","access-technologies":["lte"],"signal-quality":{"value":"71"}},"3gpp":{"operator-name":"Test Carrier"}}}'
X
stand_in rime <<X
#!/bin/sh
case "\$*" in
    "permissions list --json") cat "$here/fixtures/permissions-list.json" ;;
    "permissions revoke"*) echo "\$*" >> "$W/rime.log" ;;
    "remote earbuds"*) echo "\$*" >> "$W/rime.log"; exec "$here/fixtures/rime-remote-earbuds" "\$3" ;;
    "remote computers list --json") cat "$W/computers.json" ;;
    "remote computers add"*) read -r code; echo "\$* \$code" >> "$W/rime.log"
        [ "\$code" = 123456 ] || { echo "rime: That was not the code. Show a new one." >&2; exit 1; }
        echo '[{"id":"-Laptop_0123456","name":"Laptop","health":false}]' > "$W/computers.json" ;;
    "remote computers health"*) echo "\$*" >> "$W/rime.log"
        echo '[{"id":"-Laptop_0123456","name":"Laptop","health":true}]' > "$W/computers.json" ;;
esac
X
echo "[]" > "$W/computers.json"
# A desktop's wallpaper daemon that does not answer: the phone draws its own.
stand_in awww <<X
#!/bin/sh
echo "\$*" >> "$W/awww.log"; sleep 0.5; exit 1
X
mkdir "$W/buds"; export RIME_BUDS_DIR="$W/buds"
cp "$here/fixtures/rime-buds-state.json" "$W/buds/buds.json"
ln -s "$here/fixtures/rime-buds" "$W/bin/rime-buds"
# A phone's /sys: a panel, a touchscreen and a battery with drivers, nothing else.
hw="$W/hw"
mkdir -p "$hw/sys/class/drm/card0-DSI-1" "$hw/sys/class/input/event0/device/capabilities" "$hw/sys/class/power_supply/battery"
echo connected > "$hw/sys/class/drm/card0-DSI-1/status"; echo 1080x2400 > "$hw/sys/class/drm/card0-DSI-1/modes"
echo test_touch > "$hw/sys/class/input/event0/device/name"
for c in "abs 60000000000000" "key 400 0 0 0 0 0" "ff 0"; do echo "${c#* }" > "$hw/sys/class/input/event0/device/capabilities/${c%% *}"; done
echo Battery > "$hw/sys/class/power_supply/battery/type"; echo 83 > "$hw/sys/class/power_supply/battery/capacity"; echo Discharging > "$hw/sys/class/power_supply/battery/status"
export RIME_HW_ROOT="$hw"
# The motor: it writes down what would be felt.
printf '#!/bin/sh\necho ready\nexec cat >> "%s/felt.log"\n' "$W" > "$W/bin/motor"; chmod +x "$W/bin/motor"; : > "$W/felt.log"
export RIME_HAPTICS="$W/bin/motor"

# Drawn as with a GPU, wherever this runs. QT_QUICK_BACKEND=software is a phone without.
export QT_QUICK_BACKEND="${QT_QUICK_BACKEND-}"
export RIME_SHELL_DIR="$root" XDG_DATA_DIRS="$W/none" LC_ALL=C.UTF-8
ln -s "$root/bin/rime-shell-mobile" "$root/bin/rime-settings" "$W/bin/"
mkdir -p "$XDG_DATA_HOME/applications"; cp "$root/dots-extra/settings-app/org.rimeos.Settings.desktop" "$XDG_DATA_HOME/applications/"
# One that brings its own drawing, which is drawn anew for every scale.
echo '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><circle cx="32" cy="32" r="30" fill="#c43"/></svg>' > "$W/zebra.svg"
printf '[Desktop Entry]\nType=Application\nName=Zebra\nExec=true\nIcon=%s\n' "$W/zebra.svg" > "$XDG_DATA_HOME/applications/Zebra.desktop"
settings="$HOME/.config/rime-shell/src/user_data/settings.json"
echo '{"notchRadius":11}' > "$settings"
headless_rime_palette dark
headless_start labwc 1080x2400 || exit 0
"$(headless_real_wlr_randr)" --output HEADLESS-1 --scale 2.5

# ── talking to it ────────────────────────────────────────────────────────────
t()    { python3 "$here/lib/vtouch.py" "$W/touch" 1080x2400 "$@"; }
call() { rime-shell-mobile ipc call "$@" 2>/dev/null; }
until_() { local end=$(( $(date +%s%N) + $1 * 1000000000 )); shift
    until "$@"; do [ "$(date +%s%N)" -lt "$end" ] || return 1; sleep 0.05; done; }
is() { call mobile status | python3 -c 'import json,sys
try: s = json.load(sys.stdin)
except ValueError: sys.exit(1)
sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
want() { if until_ 5 is "not s['moving'] and ($2)"; then ok "$1"; else bad "$1 (state: $(call mobile status))"; fi; }
at()   { [ "$(call phonesettings current)" = "$1" ]; }
page() { if until_ 4 at "$2"; then ok "$1"; else bad "$1 (at $(call phonesettings current))"; fi; sleep 0.45; }
# press <label> [dx]: a finger on it, dx units to the side of its middle
press() { local x y; call phonesettings where "$1" >/dev/null; sleep 0.1
    read -r x y <<<"$(call phonesettings where "$1")"
    [ -n "${y:-}" ] || { bad "nothing called '$1' to press"; return 1; }
    t tap $(( (x + ${2:-0}) * 5 / 2 )) $(( y * 5 / 2 + 105 )); sleep 0.15; }
kept() { if until_ 4 node -e 'const s = JSON.parse(require("fs").readFileSync(process.argv[1])); process.exit(JSON.stringify(s[process.argv[2]]) === process.argv[3] ? 0 : 1)' "$settings" "$2" "$3" 2>/dev/null
         then ok "$1"; else bad "$1 (settings.json: $(cat "$settings"))"; fi; }
logged() { if until_ 4 grep -qxF -- "$3" "$W/$2.log" 2>/dev/null; then ok "$1"; else bad "$1 ($2: $(tail -2 "$W/$2.log" 2>/dev/null))"; fi; }
shot() { [ -n "${SHOTS:-}" ] && command -v grim >/dev/null && { mkdir -p "$SHOTS"; sleep 0.3; PATH="${PATH#"$W/bin:"}" grim "$SHOTS/$1.png"; }; return 0; }
type_() { local c p; for ((c = 0; c < ${#1}; c++)); do p="$(node -e '
const L = require(process.argv[1] + "/src/mobile/osklayout.js"), U = 1080 / 411, px = v => Math.round(v * U), ch = process.argv[2];
const h = 4 * px(52), page = /[0-9]/.test(ch) ? "symbols" : "letters", k = L.place(page, "text", false, 1080 - 2 * px(3), h).find(k => k.label === ch);
console.log(Math.round(px(3) + k.x + k.width / 2), Math.round(2400 - px(28) - (h + px(8) + px(6)) + px(4) + k.y + k.height / 2));' "$root" "${1:c:1}")"
    # shellcheck disable=SC2086
    t tap $p; sleep 0.04; done; }

# rime-watch's socket: a phone with no watch yet. It logs what it is asked and
# answers as the daemon does (rime-os docs/nixos/watch.md).
cat > "$W/watch.py" <<'X'
import json, socket, sys
s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen()
st = {"t": "status", "paired": False, "connected": False, "name": "", "battery": None, "charging": False, "notify": True, "calls": True, "media": True, "finding": False, "ringing": False, "faces": None, "changing": False, "settings": []}
faces = {"list": [{"id": i, "name": "Rime " + i.title()} for i in ("line", "stack", "hands")], "current": "line", "shown": True, "failed": False}
settings = [{"name": "always_on", "value": 0, "min": 0, "max": 1}, {"name": "brightness", "value": 128, "min": 1, "max": 255}, {"name": "screen_timeout", "value": 15, "min": 5, "max": 600}]
c, _ = s.accept()
def say(m): c.sendall((json.dumps(m) + "\n").encode())
say(st)
for line in c.makefile():
    m = json.loads(line)
    if m["t"] not in ("pair", "confirm", "find", "notify", "calls", "media", "forget", "face", "set"): continue
    print(json.dumps(m, separators=(",", ":")), file=open(sys.argv[2], "a"), flush=True)
    if m["t"] == "pair": say({"t": "pairing", "state": "confirm", "code": "482 913", "why": ""})
    elif m["t"] == "confirm":
        if m["ok"]: st.update(paired=True, connected=True, name="Galaxy Watch Ultra", battery=81, faces=faces, settings=settings)
        say({"t": "pairing", "state": "done" if m["ok"] else "failed", "code": "", "why": "" if m["ok"] else "The numbers did not match"})
    elif m["t"] == "find": st["finding"] = m["on"]
    elif m["t"] in ("notify", "calls", "media"): st[m["t"]] = m["on"]
    elif m["t"] == "face": faces.update(current=m["id"], shown=False)
    elif m["t"] == "set": next(x for x in settings if x["name"] == m["name"])["value"] = m["value"]
    elif m["t"] == "forget": st.update(paired=False, connected=False, name="", battery=None, faces=None, settings=[])
    say(st)
X
python3 "$W/watch.py" "$XDG_RUNTIME_DIR/rime-watch.sock" "$W/watch.log" & watch=$!
rime-shell-mobile > "$W/qs.log" 2>&1 & qs=$!
until_ 20 is "s['ready'] and s['keyboardReady']" || { bad "the shell did not start"; tail -20 "$W/qs.log"; exit 1; }
sleep 0.5

echo "── at start ──"
logged "apps are given the size that is set" randr "--output HEADLESS-1 --scale 2.5"
logged "hypridle has the times that are set" idle " timeout = 45 timeout = 60 "

echo "── opening it ──"
# On the page: the dock has the other one.
t tap 930 1851; want "its icon opens it" "s['view'] == 'app' and s['apps'] == ['org.rimeos.Settings']"
page "at the list" list; shot list
press "Display"; page "a row opens its page" display; shot display
press "Back"; page "the arrow at the top goes back" list

echo "── display ──"
press "Display"; page "display" display
press "Larger"; logged "a size is asked of the compositor" randr "--output HEADLESS-1 --scale 3"; kept "and kept" appScale 3
kept "what else was in the file still is" notchRadius 11
press "Normal"; logged "and back" randr "--output HEADLESS-1 --scale 2.5"
mode() { until_ 4 grep -qE "\"mode\": *\"$1\"" "${settings%/*}/wallpaper.json"; }
press "Dark theme"; if mode light; then ok "light at once"; else bad "light: $(cat "${settings%/*}/wallpaper.json")"; fi; sleep 0.8; shot light
press "Dark theme"; if mode dark && [ ! -e "$W/awww.log" ]; then ok "and dark, waiting for no wallpaper daemon"; else bad "dark, daemon asked: $(cat "$W/awww.log" 2>/dev/null)"; fi; sleep 0.8
press "Tinted"; kept "tinted icons" iconStyle '"tinted"'
# A swipe shows a window that is told its scale then: the icons load again under their tint.
t swipe 540 2385 540 1300 120; sleep 1.5; want "home stands with tinted icons" "s['view'] == 'home'"
call phonesettings open display >/dev/null; page "and back to it" display
press "Their own colours"; kept "and back" iconStyle '"colour"'
press "2 min"; logged "a new time restarts hypridle with it" idle " timeout = 105 timeout = 120 "; kept "kept" screenTimeout 120
eq "one hypridle runs" "$(pgrep -cf "sleep 600" -P "$qs")" "$(( 1 ))"

echo "── touch ──"
call phonesettings open touch >/dev/null; page "touch" touch; shot touch
# Over the page's name: with the edge off, a swipe over a row would press the row.
left() { t swipe 8 350 500 370 180; sleep 0.6; }
# The page comes with the finger, and back with it.
along() { local v; v="$(call phonesettings where "Swipe in from the left edge")"; v=${v% *}; [ -n "$v" ] && [ $((v - x0)) -ge "$1" ] && [ $((v - x0)) -le "$2" ]; }
x0="$(call phonesettings where "Swipe in from the left edge")"; x0=${x0% *}
t drag 5 350 545 350 300; until_ 2 along 206 226 && ok "the page comes with a finger from the side" || bad "the page is not under the finger (at $(call phonesettings where "Swipe in from the left edge"), from $x0)"
shot half; t on 545 350 60 350 300 'then' wait 150 'then' up
until_ 3 along 0 0 && ok "and goes back with it" || bad "it did not go back"
eq "to where it was" "$(call phonesettings current)" touch
press "Swipe in from the left edge"; kept "back from the left, off" backLeft false
left; eq "and the edge does nothing" "$(call phonesettings current)" touch
press "Swipe in from the left edge"; kept "on again" backLeft true
left; eq "and it goes back" "$(call phonesettings current)" list
call phonesettings open touch >/dev/null; page "touch again" touch
press "Swipe in from the right edge"; kept "back from the right, off" backRight false
press "Swipe in from the right edge"; kept "and on" backRight true
press "Wide"; kept "the edge's width" backEdge 32
press "Narrow"; kept "and back" backEdge 12
press "Off"; kept "holding the bar, off" pillHoldMs 0
t swipe 540 2385 540 2384 900; sleep 0.4; want "and a hold opens nothing" "s['shade'] == 0"
press "Normal"; kept "and as it was" pillHoldMs 350
press "Suggest words"; kept "no words above the keys" suggestWords false
press "Suggest words"; kept "and again" suggestWords true
echo '{"zorbla":3}' > "${settings%/*}/mobile-words.json"; press "Forget my words"
if until_ 3 grep -qx '{}' "${settings%/*}/mobile-words.json"; then ok "what the keyboard learned is forgotten"; else bad "still there: $(cat "${settings%/*}/mobile-words.json")"; fi
press "Light"; kept "lighter ticks" haptics '"light"'; sleep 0.3; [ "$(tail -1 "$W/felt.log")" = "16 28" ] && ok "felt as it is chosen" || bad "felt: $(tail -1 "$W/felt.log")"
press "Strong"; kept "stronger" haptics '"strong"'; sleep 0.3; [ "$(tail -1 "$W/felt.log")" = "16 99" ] && ok "and that one" || bad "felt: $(tail -1 "$W/felt.log")"
press "Keys and digits too"; kept "not for keys" keyHaptics false
press "Keys and digits too"; kept "and again" keyHaptics true
press "Reduce motion"; kept "reduce motion" reduceMotion true
press "Reduce motion"; kept "and off" reduceMotion false
press "Snappy"; kept "animation speed" motionSpeed '"snappy"'

echo "── network ──"
call phonesettings open network >/dev/null; page "network" network; sleep 0.4; shot network
call phonesettings open mobile >/dev/null; page "mobile" mobile; sleep 0.4; shot mobile
press "Mobile data"; logged "mobile data" nmcli "radio wwan on"
press "Home NAS"; logged "a VPN" nmcli "connection up u1"

echo "── sound and devices ──"
call phonesettings open devices >/dev/null; page "devices" devices; shot devices
press "Watch"; page "the watch has a page over it" watch; shot watchnone
press "Pair a watch"; logged "a watch is looked for" watch '{"t":"pair"}'; sleep 0.3; shot watchcode
press "Yes, pair"; logged "the numbers match" watch '{"t":"confirm","ok":true}'; sleep 0.3
press "Ring the watch"; logged "it rings" watch '{"t":"find","on":true}'; sleep 0.2; shot watch
press "Stop ringing the watch"; logged "and stops" watch '{"t":"find","on":false}'
press "Notifications on the watch"; logged "no notifications on it" watch '{"t":"notify","on":false}'
press "Calls on the watch"; logged "no calls on it" watch '{"t":"calls","on":false}'
press "Music on the watch"; logged "no music on it" watch '{"t":"media","on":false}'
press "Rime Stack"; logged "a face is put on it" watch '{"t":"face","id":"stack"}'; sleep 0.3; shot watchface
press "Watch always shows the time"; logged "its own settings are changed" watch '{"t":"set","name":"always_on","value":1}'
press "1 min"; logged "and its screen's time" watch '{"t":"set","name":"screen_timeout","value":60}'; shot watchown
press "See readings on a computer"; sleep 0.3
press "Address"; sleep 0.6; wtype -s 120 "192.168.1.20"; press "Six digits"; sleep 0.3; wtype -s 120 "000000"; shot watchcomputer
press "Pair the computer"; logged "a computer is asked with its digits" rime "remote computers add -- 192.168.1.20 000000"; sleep 0.4; shot watchcomputerwrong
press "Six digits"; sleep 0.3; wtype -s 120 "123456"; press "Pair the computer"; sleep 0.8
press "Share readings with Laptop"; logged "and gets the readings once a person says so" rime "remote computers health -- -Laptop_0123456 on"; sleep 0.4; shot watchshared
press "Forget this watch"; press "Keep it"
eq "forgetting asks first" "$(grep -c forget "$W/watch.log")" 0
press "Forget this watch"; press "Forget"; logged "forgotten" watch '{"t":"forget"}'
press "Back"; page "back is the page under it" devices; press "Back"; page "and then the first" list
call phonesettings open sound >/dev/null; page "sound" sound; shot sound
press "Do not disturb"; want "is the shell's own switch" "s['dnd']"
press "Do not disturb"; want "both ways" "not s['dnd']"

echo "── earbuds ──"
buds() { python3 - "$W/buds/buds.json" "$1" <<'X'
import json, os, sys
path, change = sys.argv[1:]
s = json.load(open(path)); exec(change)
json.dump(s, open(path + ".test", "w")); os.replace(path + ".test", path)
X
sleep 0.4; }
asked() { logged "$1" buds/buds "$2"; sleep 0.35; }
call phonesettings open devices >/dev/null; page "devices again" devices; sleep 0.3; shot devicesbuds
press "WF-1000XM6"; page "the earbuds have a page" earbuds; shot buds
if [ -n "$(call phonesettings where "Ambient level")" ]; then bad "the ambient level shows while noise is cancelled"; else ok "no ambient level while noise is cancelled"; fi
press "Ambient"; asked "ambient sound" "set noise -- ambient"
: > "$W/buds/buds.log"
read -r bx by <<<"$(call phonesettings where "Ambient level")"
if [ -n "${by:-}" ]; then t swipe $((bx * 5 / 2)) $((by * 5 / 2 + 105)) $((bx * 5 / 2 + 420)) $((by * 5 / 2 + 105)) 600 400; else bad "no ambient level to drag"; fi
sleep 0.6; shot budsambient
level="$(sed -n 's/^set ambient-level -- //p' "$W/buds/buds.log" | tail -1)"
if [ "${level:-0}" -gt 12 ]; then ok "a drag raises the ambient level"; else bad "the ambient level went to '${level:-nothing}'"; fi
if [ "$(wc -l < "$W/buds/buds.log")" -le 4 ]; then ok "without a change for every pixel"; else bad "$(wc -l < "$W/buds/buds.log") changes for one drag"; fi
press "Focus on voices"; asked "focus on voices" "set focus-on-voice -- on"
echo "the earbuds are not connected" > "$W/buds/refuse"
press "Speak-to-Chat"; asked "Speak-to-Chat" "set speak-to-chat -- on"
sleep 0.3; shot budsrefused; : > "$W/buds/buds.log"
press "Speak-to-Chat"; asked "refused, it is off again and can be asked for once more" "set speak-to-chat -- on"
press "More earbud settings"; sleep 0.4; shot budsmore
press "Custom 1"; asked "an equaliser preset" "set equaliser -- user-1"; shot budseq
read -r bx by <<<"$(call phonesettings where "1k Hz")"; read -r bx by <<<"$(call phonesettings where "1k Hz")"
if [ -n "${by:-}" ]; then t swipe $((bx * 5 / 2)) $((by * 5 / 2 + 105)) $((bx * 5 / 2)) $((by * 5 / 2 - 400)) 300; asked "a band of it" "set equaliser-bands -- 0 0 0 0 0 6 0 0 0 0"; else bad "no equaliser bars"; fi
press "Two devices at once"; asked "one device only" "set multipoint -- off"
press "Test laptop"; asked "play from another device" "set play-from -- AA:BB:CC:00:00:02"
press "30 minutes"; asked "auto power off" "set auto-power-off -- 30-min"; shot budspower
call phonesettings open sound >/dev/null; page "away" sound; call phonesettings open earbuds >/dev/null; page "and back, at the top" earbuds
buds 's["wearing"] = {"left": False, "right": False}'
: > "$W/buds/buds.log"; press "Cancel noise"; sleep 0.5
eq "with neither worn, noise control is not tried" "$(cat "$W/buds/buds.log")" ""; shot budsoff
buds 's["wearing"] = {"left": True, "right": True}; s["link"] = "busy"'; shot budsbusy
press "Try again"; asked "another try, when they were in use elsewhere" "refresh"
logged "after asking your other computers to let go" rime "remote earbuds controls --json"
buds 's["device"]["connected"] = False'
eq "gone with the earbuds" "$(call phonesettings where "Ambient")" ""
sleep 0.4; shot budsaway
if [ -n "$(call phonesettings where "Connected to desk. Left 80%, right 75%")" ]; then ok "and says which computer has them"; else bad "nothing says where they are"; fi
press "Use here"; logged "Use here asks the other computers" rime "remote earbuds here --json"
sleep 0.8; if [ -n "$(call phonesettings where "Ambient")" ]; then ok "and the controls are back"; else bad "no controls after Use here"; fi
eq "asked where they are once, not over and over" "$(grep -c "earbuds where" "$W/rime.log")" 1

echo "── the PIN ──"
call phonesettings open lock >/dev/null; page "lock" lock; shot lock
press "None"; kept "notifications while locked" lockNotifications '"none"'
press "App only"; kept "and only the app" lockNotifications '"hidden"'
press "Change PIN or password"; press "Current PIN or password"; want "a field brings the keyboard" "s['keyboard']"
fields() { press "Current PIN or password"; type_ "$1"; press "New one, 6 or more"; type_ "$2"; press "New one again"; type_ "$3"; }
page_key() { local p; p="$(node -e '
const L = require(process.argv[1] + "/src/mobile/osklayout.js"), U = 1080 / 411, px = v => Math.round(v * U), h = 4 * px(52);
const k = L.place("letters", "text", false, 1080 - 2 * px(3), h).find(k => k.kind === "page");
console.log(Math.round(px(3) + k.x + k.width / 2), Math.round(2400 - px(28) - (h + px(8) + px(6)) + px(4) + k.y + k.height / 2));' "$root")"
    # shellcheck disable=SC2086
    t tap $p; sleep 0.05; }
sleep 0.4; page_key; fields 9999 482913 482913     # the keys stay on their digits from field to field
shot pin; press "Change"; sleep 0.6
logged "a wrong current one is asked about" passwd-wrong wrong
eq "and changes nothing" "$(cat "$W/passwd.log" 2>/dev/null)" ""
shot pinwrong
press "Cancel"; press "Change PIN or password"
press "Current PIN or password"; sleep 0.4; page_key; fields 2580 482913 482913
press "Change"; logged "the right one is changed, by passwd's input alone" passwd "482913/482913"
want "and the keyboard leaves with the fields" "not s['keyboard']"
if grep -rqF 482913 "$W/qs.log" "$HOME"; then bad "the new PIN was written somewhere"; else ok "the new PIN is in no log and no file"; fi

echo "── hardware ──"
call phonesettings open hardware >/dev/null; page "hardware" hardware; sleep 0.4; shot hardware
press "Touchscreen"; press "Try it"; sleep 0.3
t swipe 100 400 1000 400 200; sleep 0.2; shot touchtest
press "Done"; press "Works"
if until_ 4 grep -q '"touch":{"works":true' "$HOME/.config/rime-shell/src/user_data/hardware.json" 2>/dev/null; then ok "a person's verdict is kept"; else bad "the verdict was not kept"; fi
shot hardwaresaid

echo "── battery and storage ──"
# rime-power as rime-os has it (docs/mobile/power.md), after five sleeps that failed.
echo "off until a restart: 5 sleeps in a row failed, last at usb" > "$W/sleep"
stand_in rime-power <<X
#!/bin/sh
case "\$2" in on) echo on > "$W/sleep" ;; off) echo "off: turned off by hand" > "$W/sleep" ;; esac
cat "$W/sleep"
X
stand_in sudo <<X
#!/bin/sh
echo "\$*" >> "$W/sudo.log"
[ "\$1 \$2 \$3" = "-n rime-power sleep" ] || exit 1
shift; exec "\$@"
X
call phonesettings open battery >/dev/null; page "battery" battery; sleep 0.3; shot battery
press "Sleep when the screen is off"; logged "a phone that stopped sleeping by itself is told to again" sudo "-n rime-power sleep on"
sleep 0.4; press "Sleep when the screen is off"; logged "and not to" sudo "-n rime-power sleep off"; sleep 0.3; shot batterynosleep
press "Screen off after"; page "leads to where that is set" display
call phonesettings open storage >/dev/null; page "storage" storage; sleep 0.6; shot storage

echo "── update, search, closing ──"
call phonesettings open update >/dev/null; page "update" update; shot update
press "Back"; page "back" list
press "Search settings"; want "search brings the keyboard" "s['keyboard']"; sleep 0.3
type_ "dark"; sleep 0.3; shot search
press "Dark theme"; page "a thing found opens its page" display
eq "an unknown page is refused" "$(rime-settings nowhere)" "unknown page: nowhere"
t swipe 540 2385 540 1300 120; want "home" "s['view'] == 'home'"
rime-settings sound >/dev/null; want "rime-settings brings it back" "s['view'] == 'app'"; page "at the page it names" sound
t swipe 540 2385 540 1650 350 200; want "the switcher" "s['view'] == 'switcher'"
t swipe 540 1100 540 300 150; want "thrown away, it closes" "s['apps'] == []"
if until_ 3 at closed; then ok "and is gone"; else bad "still $(call phonesettings current)"; fi
rime-settings update >/dev/null; want "and opens again, from nothing" "s['view'] == 'app' and s['apps'] == ['org.rimeos.Settings']"

echo "── the log ──"
if grep -E "TypeError|ReferenceError|is not a type|Binding loop|Unable to assign|Cannot (read|assign|call)|src/mobile/.*(WARN|rror)" "$W/qs.log" | grep -v textinput; then bad "QML complaints (above)"; else ok "no QML complaint in the whole run"; fi
[ -z "$(headless_privileged_calls)" ] && ok "no privilege helper was called" || bad "privileged calls: $(headless_privileged_calls)"

echo
echo "run-mobile-settings-test: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
