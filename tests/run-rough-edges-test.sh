#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-rough-edges-test.sh — the bar's bell, battery and clock in real windows
#  on a headless compositor. See tests/rough-edges-test.qml for what is
#  asserted; tests/check-shell-rough-edges.sh is the static half.
#
#      ./tests/run-rough-edges-test.sh
#
#  The session bus is headless.sh's private one (the shell's notification
#  server registers there and the test sends to it with gdbus). UPower is
#  tests/fake-upower-mpris.py on a private second bus standing in for the
#  system bus, so the battery is the same laptop battery on every machine and
#  nothing reads the host's.
#
#  Skips (status 0) without quickshell, labwc, gdbus, dbus-daemon or
#  python3-dbus.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"

headless_require quickshell labwc gdbus dbus-daemon python3
python3 -c 'import dbus, gi' 2>/dev/null || { echo "SKIP: python3-dbus / gi not installed"; exit 0; }

# Quickshell resolves imports only inside the config's own folder, so the test
# runs from a copy at the repository root, where src/ is inside it.
staged="$root/.rough-edges-test.qml"
sed 's#"\.\./src#"src#' "$here/rough-edges-test.qml" >"$staged"

sys_pid=""; up_pid=""
cleanup() {
    [ -n "$up_pid" ] && kill "$up_pid" 2>/dev/null
    [ -n "$sys_pid" ] && kill "$sys_pid" 2>/dev/null
    rm -f "$staged"
    headless_cleanup
}
trap cleanup EXIT INT TERM

headless_begin

# ── The stand-in system bus, with the fake UPower on it ─────────────────────
cat > "$HEADLESS_W/sys.conf" <<CONF
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <type>system</type>
  <listen>unix:dir=$HEADLESS_W</listen>
  <auth>EXTERNAL</auth>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
CONF
dbus-daemon --config-file="$HEADLESS_W/sys.conf" --fork --print-address=3 --print-pid=4 \
    3>"$HEADLESS_W/sys.addr" 4>"$HEADLESS_W/sys.pid"
sys_pid="$(cat "$HEADLESS_W/sys.pid")"
DBUS_SYSTEM_BUS_ADDRESS="$(head -1 "$HEADLESS_W/sys.addr")"
export DBUS_SYSTEM_BUS_ADDRESS
python3 -I "$here/fake-upower-mpris.py" 1 "$HEADLESS_W/up.ready" >"$HEADLESS_W/up.log" 2>&1 &
up_pid=$!
for _ in $(seq 1 50); do [ -e "$HEADLESS_W/up.ready" ] && break; sleep 0.1; done
[ -e "$HEADLESS_W/up.ready" ] || { echo "RESULT: the fake UPower did not start"; cat "$HEADLESS_W/up.log"; exit 1; }

headless_start labwc || exit 0

log="$HEADLESS_W/shell.log"
QT_LOGGING_RULES="qml=true" timeout 90 quickshell -p "$staged" >"$log" 2>&1
plain="$(sed 's/\x1b\[[0-9;]*m//g' "$log")"

grep -oE '(PASS|FAIL)  .*' <<<"$plain" | sed 's/^/  /'

extra_fail=0
errors="$(grep -E 'ReferenceError|TypeError|is not defined|Cannot assign' <<<"$plain" || true)"
if [ -n "$errors" ]; then
    echo "  FAIL  the modules logged script errors: $(head -3 <<<"$errors" | tr '\n' '|')"
    extra_fail=1
else
    echo "  PASS  the modules logged no script error"
fi

summary="$(grep -o 'passed=[0-9]* failed=[0-9]*' <<<"$plain" | tail -1)"
if [ -z "$summary" ]; then
    tail -30 <<<"$plain"
    echo "RESULT: the test did not run to completion"
    exit 1
fi
p="${summary#passed=}"; p="${p%% *}"
f="${summary##*failed=}"
echo "RESULT: $((p + 1 - extra_fail)) passed, $((f + extra_fail)) failed"
[ "$f" -eq 0 ] && [ "$extra_fail" -eq 0 ]
