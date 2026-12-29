#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  phone-app.sh: the rig the phone apps' suites share (run-computers-app-test.sh,
#  run-store-app-test.sh). Sourced after headless.sh.
#
#  An app in its own window under a headless labwc at 1080x2230, scale 2.5: the
#  room the phone's shell gives an app. Taps and drags go in through the
#  touchscreen of tests/mobile-touch-shim.c; there is no pointer. The app's
#  helper is a script that writes every command it gets to $W/asked.
#
#  The suite sets, before phone_app_begin:
#    app      its launcher in bin/            target  its IPC target
#    suite    the name in the last line       here, root
# ─────────────────────────────────────────────────────────────────────────────
# shellcheck disable=SC2154  # app, target, suite, here and root are the suite's

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

phone_app_begin() {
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
}

phone_app_start() {
headless_start labwc 1080x2230 || exit 0
rr="$(headless_real_wlr_randr)"
"$rr" --output HEADLESS-1 --scale 2.5; sleep 0.3
}

# ── talking to it ────────────────────────────────────────────────────────────
# Positions are in the app's own units: a 432x892 window.
u() { local a=(); for v in "$@"; do case "$v" in [0-9]*) a+=("$(awk -v v="$v" 'BEGIN { printf "%.1f", v * 2.5 }')") ;; *) a+=("$v") ;; esac; done; echo "${a[@]}"; }
t() { # shellcheck disable=SC2046  # words
    python3 "$here/lib/vtouch.py" "$W/touch" 1080x2230 $(u "$@"); }
# Times are not lengths: these take them apart.
hold()  { python3 "$here/lib/vtouch.py" "$W/touch" 1080x2230 hold "$(u "$1")" "$(u "$2")" "$3"; }
swipe() { # shellcheck disable=SC2046
    python3 "$here/lib/vtouch.py" "$W/touch" 1080x2230 swipe $(u "$1" "$2" "$3" "$4") "$5" "${6:-0}"; }
state() { "$root/bin/$app" ipc call "$target" status 2>/dev/null; }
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
place() { "$root/bin/$app" ipc call "$target" where "$1" 2>/dev/null | python3 -c 'import json,sys
try: w = json.load(sys.stdin)
except ValueError: sys.exit(1)
if not w or not w["on"]: sys.exit(1)
print(round(w["x"]), round(w["y"]))'; }
press() {
    local at
    until_ 4 place "$1" >/dev/null || { bad "there is nothing to press called \"$1\" (state: $(state))"; echo "$suite: stopped, passed=$pass failed=$fail"; exit 1; }
    # A page on its way in or out: what is on it is not yet where it will be.
    until_ 3 is "not s.get('moving')"
    at="$(place "$1")"
    # shellcheck disable=SC2086  # two words
    t tap $at; sleep 0.1; }
say_() { printf '%s\n' "$1" > "$W/say"; }
shot() { [ -n "${SHOTS:-}" ] && command -v grim >/dev/null && { mkdir -p "$SHOTS"; sleep 0.45; PATH="${PATH#"$W/bin:"}" grim "$SHOTS/$1.png"; }; return 0; }
# The pause is for the app to take the new keyboard's keymap.
typed() { wtype -s 120 "$1"; sleep 0.1; }

# ── the same app in the phone's own shell ───────────────────────────────────
# The whole phone: the shell, its keyboard, and the app started from its icon.
# Positions here are the panel's own pixels.
phone_shell_start() { # <desktop file> [environment for the shell]
[ -n "$qs" ] && { kill "$qs" 2>/dev/null; wait "$qs" 2>/dev/null; }
"$rr" --output HEADLESS-1 --custom-mode 1080x2400 --scale 2.5
export XDG_DATA_DIRS="$W/none"
mkdir -p "$XDG_DATA_HOME/applications"
# The log says what the app draws: every frame ends in a wl_surface.commit.
printf '#!/bin/sh\nWAYLAND_DEBUG=1 exec "%s" "$@" >> "%s" 2>&1\n' "$root/bin/$app" "$W/wayland.log" > "$W/bin/traced"; chmod +x "$W/bin/traced"
sed "s|^Exec=.*|Exec=$W/bin/traced|; /^Icon=/d" "$1" > "$XDG_DATA_HOME/applications/$(basename "$1")"
"$root/bin/rime-shell-mobile" > "$W/shell.log" 2>&1 & qs=$!
until_ 20 phone "s['ready'] and s['keyboardReady']" || bad "the phone's shell did not start: $(tail -5 "$W/shell.log")"
sleep 0.7
}
p() { python3 "$here/lib/vtouch.py" "$W/touch" 1080x2400 "$@"; }
phone() { "$root/bin/rime-shell-mobile" ipc call mobile status 2>/dev/null | python3 -c 'import json,sys
try: s = json.load(sys.stdin)
except ValueError: sys.exit(1)
sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
# still <what>: no frame in two seconds in which nothing happens. One is let by
# for a "3 min" that turns 4.
frames() { grep -cE 'wl_surface#[0-9]+\.commit' "$W/wayland.log"; }
still() { local a b; sleep 1; a=$(frames); sleep 2; b=$(frames)
    if [ "$a" -gt 3 ] && [ $((b - a)) -le 1 ]; then ok "$1"; else bad "$1: $((b - a)) frames in two seconds, after $a"; fi; }
# Down by the status bar: the app's own units, on the panel.
phone_press() {
    local at x y
    until_ 4 place "$1" >/dev/null || { bad "there is nothing to press called \"$1\" (state: $(state))"; echo "$suite: stopped, passed=$pass failed=$fail"; exit 1; }
    at="$(place "$1")"; read -r x y <<<"$at"
    p tap $((x * 5 / 2)) $(((y + 40) * 5 / 2)); sleep 0.1; }
# A finger from the side takes the page with it, and may take it back.
# follows <a thing on the page>
follows() {
    local x0 x; x0="$(place "$1")"; x0=${x0% *}
    along() { x="$(place "$1")" && [ $((${x% *} - x0)) -ge "$2" ] && [ $((${x% *} - x0)) -le "$3" ]; }
    p drag 5 1200 545 1200 300
    until_ 2 along "$1" 206 226 && ok "the page comes with a finger from the side" || bad "the page is not under the finger: $1 at ${x:-nowhere}, from $x0"
    shot phone-half; p on 545 1200 60 1200 300 'then' wait 150 'then' up
    until_ 3 along "$1" 0 0 && ok "and goes back with it" || bad "it did not go back: $1 at ${x:-nowhere}, from $x0"
}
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

phone_app_end() {
    echo
    echo "$suite: passed=$pass failed=$fail"
    [ "$fail" -eq 0 ]
}
