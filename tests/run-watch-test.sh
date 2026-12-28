#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  The phone shell and a watch: src/services/WatchService.qml and
#  src/mobile/WatchNotes.qml against a stand-in for rime-watch's socket.
#
#  tests/watch-test.py is the stand-in and says what is checked: notifications
#  to the watch, the answers from it as the real D-Bus signals an app gets, Do
#  Not Disturb both ways, a phone being looked for, pairing, and rime-watch
#  arriving late or restarting. rime-os tests rime-watch itself.
#
#  HOME, XDG_* and the session bus are private and the platform is offscreen.
#  Skips cleanly (status 0) without quickshell, gdbus or notify-send.
#  Run from the repository root: ./tests/run-watch-test.sh
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
for tool in quickshell gdbus notify-send python3; do
    command -v "$tool" >/dev/null 2>&1 || { echo "SKIP: $tool not installed"; exit 0; }
done

W="$(mktemp -d)"
staged="$root/.watch-test.qml"
qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; rm -f "$staged"; rm -rf "$W"; return 0; }
trap cleanup EXIT INT TERM
cp "$here/watch-test.qml" "$staged"

export HOME="$W/home" XDG_DATA_HOME="$W/home/.local/share" XDG_CONFIG_HOME="$W/config"
export XDG_CACHE_HOME="$W/cache" XDG_STATE_HOME="$W/state" XDG_RUNTIME_DIR="$W/run"
mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME" "$XDG_RUNTIME_DIR"
chmod 0700 "$XDG_RUNTIME_DIR"
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
export QT_QPA_PLATFORM=offscreen

timeout 120 quickshell -p "$staged" > "$W/qs.log" 2>&1 &
qs=$!
python3 "$here/watch-test.py" "$staged" "$XDG_RUNTIME_DIR"; status=$?
log="$(sed 's/\x1b\[[0-9;]*m//g' "$W/qs.log")"
if printf '%s\n' "$log" | grep -E "TypeError|ReferenceError|Cannot read propert"; then
    echo "  FAIL  script errors in the shell"; status=1
fi
[ "$status" = 0 ] || printf '%s\n' "$log" | tail -30
exit "$status"
