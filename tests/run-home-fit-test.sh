#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-home-fit-test.sh — nothing on the Dashboard's Home page is elided or
#  cut, at 1366x768 and at 1920x1080. See tests/home-fit-test.qml.
#
#      ./tests/run-home-fit-test.sh
#      HOME_FIT_SETTINGS='{"key":value}' ./tests/run-home-fit-test.sh
#
#  Each size is its own headless labwc session. The player card needs a
#  player: tests/fake-upower-mpris.py provides one on the private session
#  bus (and a laptop battery on a private system bus, which Home does not
#  read). HOME_FIT_SETTINGS is written as the shell's settings.json, so the
#  same assertions can run with a setting on.
#
#  Skips (status 0) without quickshell, labwc, dbus-daemon or python3-dbus.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"

headless_require quickshell labwc dbus-daemon python3
python3 -c 'import dbus, gi' 2>/dev/null || { echo "SKIP: python3-dbus / gi not installed"; exit 0; }

staged="$root/.home-fit-test.qml"
sed 's#"\.\./src#"src#' "$here/home-fit-test.qml" >"$staged"
trap 'rm -f "$staged"' EXIT

run_mode() {   # run_mode WxH → prints the suite's lines, returns its status
    local mode="$1"
    sys_pid=""; up_pid=""   # global in this subshell: the EXIT trap reads them after return
    # shellcheck disable=SC2329  # invoked by the trap
    cleanup_mode() {
        [ -n "$up_pid" ] && kill "$up_pid" 2>/dev/null
        [ -n "$sys_pid" ] && kill "$sys_pid" 2>/dev/null
        headless_cleanup
    }
    trap cleanup_mode EXIT INT TERM
    headless_begin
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
    [ -e "$HEADLESS_W/up.ready" ] || { echo "  FAIL  $mode: the fake player did not start"; return 1; }

    headless_start labwc "$mode" || return 0
    local ud="$HOME/.config/rime-shell/src/user_data"
    mkdir -p "$ud"
    printf '%s\n' "${HOME_FIT_SETTINGS:-{\}}" > "$ud/settings.json"
    headless_rime_palette dark

    local log="$HEADLESS_W/shell.log"
    QT_LOGGING_RULES="qml=true" timeout 60 quickshell -p "$staged" >"$log" 2>&1
    local plain
    plain="$(sed 's/\x1b\[[0-9;]*m//g' "$log")"
    grep -oE '(PASS|FAIL)  .*' <<<"$plain" | sed 's/^/  /'
    local errs
    errs="$(grep -E 'ReferenceError|TypeError' <<<"$plain" | grep -E 'home/|Dashboard|TabSwitcher' || true)"
    if [ -n "$errs" ]; then
        echo "  FAIL  $mode: script errors on Home: $(head -3 <<<"$errs" | tr '\n' '|')"
        return 1
    fi
    local summary
    summary="$(grep -o 'passed=[0-9]* failed=[0-9]*' <<<"$plain" | tail -1)"
    [ -n "$summary" ] || { tail -20 <<<"$plain"; echo "  FAIL  $mode: the suite did not finish"; return 1; }
    [ "${summary##*failed=}" -eq 0 ]
}

status=0
for mode in 1366x768 1920x1080; do
    echo "── $mode"
    ( run_mode "$mode" ) || status=1
done
if [ "$status" -eq 0 ]; then echo "RESULT: nothing on Home is elided or cut at 1366x768 or 1920x1080"
else echo "RESULT: something on Home is elided or cut"; fi
exit "$status"
