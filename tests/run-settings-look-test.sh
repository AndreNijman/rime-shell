#!/usr/bin/env bash
# The new look of Settings (SettingsLook), opened as a real window on a headless
# compositor and worked with real keys: the sidebar, the search, Escape, the
# way back to the classic look, and what is left running afterwards.
#
#     ./tests/run-settings-look-test.sh
#
# Skips (status 0) without quickshell, a compositor or wtype.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell wtype python3

staged="$root/.settings-look-test.qml"
pid=""; held=""
cleanup() {
    [ -n "$held" ] && kill "$held" 2>/dev/null
    [ -n "$pid" ] && kill "$pid" 2>/dev/null
    rm -f "$staged"
    headless_cleanup
}
trap cleanup EXIT INT TERM

headless_begin
printf '{"barStyle":"drift","animDuration":320}' > "$HOME/.config/rime-shell/src/user_data/settings.json"
headless_start "" 1920x1080 || exit 0
# A keyboard that stays plugged in, as on a real machine. Each wtype below plugs
# one in and takes it out again, and a shell that is busy drawing at that moment
# is left without any.
wtype -s 600000 & held=$!
cp "$here/settings-look-test.qml" "$staged"
cd "$root" || exit 1
log="$HEADLESS_W/look.log"
quickshell -p "$staged" > "$log" 2>&1 & pid=$!
for _ in $(seq 1 80); do grep -q "Configuration Loaded\|Failed to load" "$log" && break; sleep 0.25; done
grep -q "Configuration Loaded" "$log" || { echo "FAIL: the window never loaded"; tail -20 "$log"; exit 1; }

pass=0; fail=0
call() { quickshell -p "$staged" ipc call "$@" 2>/dev/null; }
# want NAME PYTHON: true about the state within four seconds
want() {
    local s="" _
    for _ in $(seq 1 16); do
        s="$(call test state)"
        if python3 -c 'import json,sys; s=json.loads(sys.argv[1]); sys.exit(0 if eval(sys.argv[2]) else 1)' "$s" "$2" 2>/dev/null; then
            echo "  PASS  $1"; pass=$((pass + 1)); return 0
        fi
        sleep 0.25
    done
    echo "  FAIL  $1"; echo "        wanted $2"; echo "        got    $s"; fail=$((fail + 1))
}
key() { local k; for k in "$@"; do wtype -k "$k"; sleep 0.15; done; }

want "closed: at most the first page is built and no window is mapped" "s['look'] and s['built'] <= 1 and not s['visible']"
call nexus open appearance; sleep 0.8
key Shift_L                                   # the first key of a session is lost
want "it opens with the keys in the sidebar, one page built" "s['visible'] and s['where'] == 'sidebar' and s['built'] == 1"
key Down;  want "Down goes to the next page"  "s['page'] == 'layout' and s['where'] == 'sidebar'"
key Up;    want "Up goes back"                "s['page'] == 'appearance'"
key End;   want "End is the last page"        "s['page'] == 'misc'"
key Home;  want "Home is the first"           "s['page'] == 'appearance'"
want "pages are built when they are visited"  "s['built'] <= 4"
key Down Right
want "Right goes into the page, with the ring" "s['page'] == 'layout' and s['where'] == 'page' and s['ring']"
wtype -M ctrl -k f -m ctrl; sleep 0.3
want "Ctrl F is the search"                   "s['focus'] == 'navSearch'"
wtype "night light"; sleep 0.3
want "typing finds rows"                      "s['query'] == 'night light' and s['found'] >= 1"
key Escape; want "Escape clears the search first" "s['query'] == '' and s['open']"
wtype "zzzqqq"; sleep 0.3
want "nonsense finds nothing"                 "s['query'] == 'zzzqqq' and s['found'] == 0"
key Escape; wtype "night light"; sleep 0.3; key Return; sleep 0.8
want "Return goes to the row, on its page"    "s['page'] == 'display' and s['row'] == 'Night light' and s['query'] == ''"
key Escape; want "Escape then closes"         "not s['open']"
want "and the window goes"                    "not s['visible']"

call nexus open power; sleep 0.8
python3 "$here/lib/vpointer.py" 1920 1080 click 60 900
want "a press beside it lets go of the keys"  "s['away'] and s['visible']"
python3 "$here/lib/vpointer.py" 1920 1080 click 1500 850
want "and one inside takes them back"         "not s['away']"
key Shift_L Up; want "so Up changes the page again"   "s['page'] == 'remote-pair'"; call nexus open power; sleep 0.5
want "it opens at the page asked for"         "s['visible'] and s['page'] == 'power'"
call test set barStyle classic; want "the classic look, same page, still open" "not s['look'] and s['visible'] and s['page'] == 'power'"
call test set barStyle floe;    want "and back"                                "s['look'] and s['visible'] and s['page'] == 'power'"
call nexus open sound; sleep 0.5; call test set barStyle classic
want "a page the classic look does not have gives way to one it has"           "not s['look'] and s['page'] not in ('sound', 'about')"
call test set barStyle thaw; sleep 0.5

# Shape: each bar its own settings, and a picture that is the bar itself.
shape() {   # shape NAME PYTHON, about `test shape`
    local s="" _
    for _ in $(seq 1 16); do
        s="$(call test shape)"
        if python3 -c 'import json,sys; s=json.loads(sys.argv[1]); sys.exit(0 if eval(sys.argv[2]) else 1)' "$s" "$2" 2>/dev/null; then
            echo "  PASS  $1"; pass=$((pass + 1)); return 0
        fi
        sleep 0.25
    done
    echo "  FAIL  $1"; echo "        wanted $2"; echo "        got    $s"; fail=$((fail + 1))
}
call nexus open appearance; sleep 0.8
shape "Thaw has the height and the corners"  "s['rows'] == ['Corner radius', 'Bar height', 'Reset the shape']"
call test set barStyle drift; sleep 0.5
shape "Drift has its curve and its slant"    "'Slant' in s['rows'] and 'Edge curve' in s['rows'] and 'Distance from the edge' not in s['rows'] and not s['back']"
shape "the picture has a cut to look at"     "s['bar'] == 36 and s['plates'] == 2"
call test slider "Bar height"; key Right Right Right
shape "it follows a slider, and the row can be put back" "s['height'] > 36 and s['bar'] == s['height'] and s['back'] == ['Bar height']"
call test putBack "Bar height"
shape "Reset puts that one back"                         "s['height'] == 36 and s['bar'] == 36 and not s['back']"
call test set barHeight 50
call test set barStyle floe; call test set floeDrop 12; sleep 0.5
shape "Floe has its distance, and the picture too" "'Distance from the edge' in s['rows'] and 'Slant' not in s['rows'] and s['drop'] == 12 and s['bar'] == 56"
call test set floeDrop 6; call test set barHeight 36; call test set barStyle thaw; sleep 0.5

call test sweep
swept=""; for _ in $(seq 1 120); do swept="$(call test swept)"; [ -n "$swept" ] && break; sleep 0.5; done
if python3 -c 'import json,sys; s=json.loads(sys.argv[1]); sys.exit(0 if s["pages"] >= 20 and s["rows"] >= 80 and not s["missing"] else 1)' "$swept" 2>/dev/null; then
    echo "  PASS  every row the search lists is on its page"; pass=$((pass + 1))
else echo "  FAIL  every row the search lists is on its page"; echo "        $swept"; fail=$((fail + 1)); fi

call nexus close; sleep 1.5
left="$(ps -o args= --ppid "$pid" | grep -v "^\[" || true)"
if ! grep -q "recover\|permissions\|gaming\|remote pair" <<<"$left"; then echo "  PASS  closed: nothing a page started is still running"; pass=$((pass + 1))
else echo "  FAIL  closed: still running"; echo "$left" | sed 's/^/        /'; fail=$((fail + 1)); fi

bad="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E "TypeError|ReferenceError|Binding loop|Cannot assign|Unable to assign|is not a type|Cannot read property" | sort | uniq -c | head -20)"
if [ -z "$bad" ]; then echo "  PASS  no script errors"; pass=$((pass + 1))
else echo "  FAIL  no script errors"; echo "$bad" | sed 's/^/        /'; fail=$((fail + 1)); fi

echo "settings-look: passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && [ "$pass" -ge 30 ]
