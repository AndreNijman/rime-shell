#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-earbuds-desktop-test.sh — Sony earbuds in the desktop's Bluetooth panel
#  (src/popups/EarbudsPanel.qml, src/services/earbuds).
#
#  The real shell in a headless labwc, on the keyboard, with stand-ins for BlueZ,
#  rime-buds and `rime remote earbuds` that log what they are asked. It says the
#  panel asks for the right thing, not that real earbuds then do it.
#
#  SHOTS=<dir> keeps a picture of each state.
#  Skips (status 0) without quickshell, labwc, wtype or grim.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wtype grim python3

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

headless_begin
W="$HEADLESS_W"; qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM
export FAKE_BLUETOOTHCTL_LOG="$W/bt.log" FAKE_NMCLI_LOG="$W/nmcli.log" RIME_BUDS_DIR="$W/buds"
mkdir "$W/buds"; : > "$W/buds/buds.log"; : > "$W/rime.log"; : > "$FAKE_BLUETOOTHCTL_LOG"
ln -sf "$here/lib/fake-nmcli" "$W/bin/nmcli"
ln -sf "$here/lib/fake-bluetoothctl" "$W/bin/bluetoothctl"
ln -sf "$here/fixtures/rime-buds" "$W/bin/rime-buds"
rm -f "$W/bin/rime"
cat > "$W/bin/rime" <<X
#!/bin/sh
case "\$*" in
    "remote earbuds"*) echo "\$*" >> "$W/rime.log"; exec "$here/fixtures/rime-remote-earbuds" "\$3" ;;
esac
exit 1
X
chmod +x "$W/bin/rime"
buds() { python3 - "$W/buds/buds.json" "$1" <<'X'
import json, os, sys
path, change = sys.argv[1:]
s = json.load(open(path)); exec(change)
json.dump(s, open(path + ".test", "w")); os.replace(path + ".test", path)
X
sleep 0.6; }
cp "$here/fixtures/rime-buds-state.json" "$W/buds/buds.json"
# The stand-in BlueZ's paired headphones, connected to another computer.
buds 's["device"].update(connected=False, address="AA:BB:CC:00:00:02")'

headless_start labwc 1920x1080 || exit 0
ud="$HOME/.config/rime-shell/src/user_data"; mkdir -p "$ud" "$HOME/.cache/rime-shell"
printf '{"barStyle":"classic","lookVersion":1,"barEnabled":false,"animDuration":320,"motionScale":1}' > "$ud/settings.json"
headless_rime_palette dark
log="$W/shell.log"
quickshell -p "$root/shell.qml" > "$log" 2>&1 &
qs=$!
for _ in $(seq 1 120); do grep -q "Configuration Loaded" "$log" && break; sleep 0.25; done
grep -q "Configuration Loaded" "$log" || { echo "RESULT: the shell did not load"; tail -20 "$log"; exit 1; }
sleep 3
panel() { quickshell -p "$root/shell.qml" ipc call bluetooth-toggle toggle >/dev/null 2>&1; sleep 2; }
keys()  { local k; for k in "$@"; do wtype -k "$k"; sleep 0.3; done; }
shot()  { [ -z "${SHOTS:-}" ] || { mkdir -p "$SHOTS"; grim "$SHOTS/$1.png"; }; }
asked() {   # asked <what> <log> <line>
    local _
    for _ in $(seq 1 20); do grep -qxF -- "$3" "$2" && { ok "$1"; return; }; sleep 0.25; done
    bad "$1 (asked: $(tr '\n' '|' < "$2"))"
}
wtype -k Shift_L; sleep 0.3

if [ -s "$W/rime.log" ]; then bad "asked before the panel opened: $(cat "$W/rime.log")"; else ok "nothing is asked until the panel opens"; fi
panel; sleep 0.5; shot away
asked "opened, it asks your computers where the earbuds are" "$W/rime.log" "remote earbuds where --json"
echo "the earbuds did not answer" > "$W/buds/stay"
# Power, settings, scan, the list, then the panel's button.
keys Tab Tab Tab Tab Tab Return
asked "Use here asks for them" "$W/rime.log" "remote earbuds here --json"
sleep 1; shot stayed; rm "$W/buds/stay"; : > "$W/rime.log"
keys Return
asked "refused, it can be asked again" "$W/rime.log" "remote earbuds here --json"
sleep 1.2; shot here
if [ -s "$FAKE_BLUETOOTHCTL_LOG" ]; then bad "BlueZ was asked too: $(cat "$FAKE_BLUETOOTHCTL_LOG")"; else ok "and not BlueZ behind its back"; fi
# With them here the button is gone: from the header again.
keys Escape; sleep 1.2; panel
keys Tab Tab Tab Tab Tab Right Return
asked "connected, noise control" "$W/buds/buds.log" "set noise -- ambient"
sleep 0.8; shot ambient
# Level, the three switches, then More settings and its first choice.
keys Tab Tab Tab Tab Tab Return; sleep 0.6; shot more
keys Tab Right Return
asked "more settings, an equaliser preset" "$W/buds/buds.log" "set equaliser -- game"
buds 's["link"] = "busy"'; keys Escape; sleep 1.2; panel; shot busy
keys Tab Tab Tab Tab Tab Return
asked "busy, your other computers let go of the controls" "$W/rime.log" "remote earbuds controls --json"
asked "and it reads them again" "$W/buds/buds.log" "refresh"
keys Escape; sleep 1.2

# Without Rime Remote it is a plain connect, also from the device's own row.
touch "$W/buds/none"; buds 's["device"]["connected"] = False'; : > "$W/buds/buds.log"
panel; shot alone
keys Tab Tab Tab Tab Down Return
asked "without Rime Remote, the row connects them" "$W/buds/buds.log" "connect"
sleep 0.6; keys Escape; sleep 1
n="$(grep -c . "$W/rime.log")"; sleep 3
if [ "$(grep -c . "$W/rime.log")" = "$n" ]; then ok "closed, nothing is asked"; else bad "asked while closed: $(tail -n 2 "$W/rime.log")"; fi

if grep -E 'TypeError|ReferenceError|is not a type|Cannot assign|Binding loop' "$log" | head -5 | grep .; then bad "the shell complained"; else ok "no complaint from the shell"; fi
printf '\nrun-earbuds-desktop-test: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
