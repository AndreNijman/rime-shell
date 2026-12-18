#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-declutter-test.sh — Declutter shell on the real Dashboard and settings
#  host (tests/declutter-test.qml), at 1366x768 with the setting read at start
#  and at 1920x1080 switched on, off and on again live. Then the same Home
#  fit assertions as run-home-fit-test.sh with the setting on: nothing elided
#  or cut at either size.
#
#      ./tests/run-declutter-test.sh
#
#  Each run is its own headless labwc session with the fake UPower and MPRIS
#  player on private buses (tests/fake-upower-mpris.py), as run-home-fit-test.
#  Skips (status 0) without quickshell, labwc, dbus-daemon or python3-dbus.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"

headless_require quickshell labwc dbus-daemon python3
python3 -c 'import dbus, gi' 2>/dev/null || { echo "SKIP: python3-dbus / gi not installed"; exit 0; }

staged="$root/.declutter-test.qml"
sed 's#"\.\./src#"src#' "$here/declutter-test.qml" >"$staged"
trap 'rm -f "$staged"' EXIT

run_mode() {   # run_mode WxH on|off
    local mode="$1" start="$2"
    sys_pid=""; up_pid=""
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
    if [ "$start" = on ]; then echo '{"declutterShell": true}' > "$ud/settings.json"
    else echo '{}' > "$ud/settings.json"; fi
    headless_rime_palette dark

    local log="$HEADLESS_W/shell.log"
    DECLUTTER_START="$start" QT_LOGGING_RULES="qml=true" timeout 90 quickshell -p "$staged" >"$log" 2>&1
    local plain
    plain="$(sed 's/\x1b\[[0-9;]*m//g' "$log")"
    grep -oE '(PASS|FAIL)  .*' <<<"$plain" | sed 's/^/  /'
    local errs
    errs="$(grep -E 'ReferenceError|TypeError' <<<"$plain" \
            | grep -E 'home/|Dashboard|DashTabBar|DashMoreMenu|TabSwitcher|NavPane|SettingsHost|CfgScroll|PowerLinkRow' || true)"
    if [ -n "$errs" ]; then
        echo "  FAIL  $mode: script errors: $(head -3 <<<"$errs" | tr '\n' '|')"
        return 1
    fi
    local summary
    summary="$(grep -o 'passed=[0-9]* failed=[0-9]*' <<<"$plain" | tail -1)"
    [ -n "$summary" ] || { tail -20 <<<"$plain"; echo "  FAIL  $mode: the suite did not finish"; return 1; }
    [ "${summary##*failed=}" -eq 0 ]
}

status=0
echo "── 1366x768, on at start"
( run_mode 1366x768 on ) || status=1
echo "── 1920x1080, switched on live"
( run_mode 1920x1080 off ) || status=1
echo "── Home with the setting on, at both sizes"
HOME_FIT_SETTINGS='{"declutterShell": true}' "$here/run-home-fit-test.sh" | sed 's/^/  /'
[ "${PIPESTATUS[0]}" -eq 0 ] || status=1

if [ "$status" -eq 0 ]; then echo "RESULT: Declutter shell does what it says, and fits"
else echo "RESULT: Declutter shell is broken somewhere"; fi
exit "$status"
