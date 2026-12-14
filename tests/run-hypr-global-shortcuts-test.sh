#!/usr/bin/env bash
# The shell's keybinds on Hyprland are global shortcuts, not a `qs ipc call`
# process per press: the shipped KeybindService's generated Lua and the
# IpcManager handlers a press reaches, checked by
# tests/hypr-global-shortcuts-test.qml.
#
#     ./tests/run-hypr-global-shortcuts-test.sh
#
# Quickshell refuses to import QML modules from outside the directory holding
# the entry point, so the harness is staged into the repo root for the run.
# It runs on a headless compositor of its own (tests/lib/headless.sh) and skips
# without quickshell. The GlobalShortcut objects themselves need Hyprland's
# protocol, which no headless compositor offers; their wiring is asserted by
# tests/check-push-to-talk.sh.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"

if ! command -v quickshell >/dev/null 2>&1; then
    printf 'SKIP  quickshell not installed\n'
    exit 0
fi

staged="$root/.hypr-global-shortcuts-test.qml"
cleanup() { rm -f "$staged"; headless_cleanup; }
trap cleanup EXIT INT TERM

headless_begin
headless_start || { printf 'SKIP  no compositor to host the harness\n'; exit 0; }
cp "$here/hypr-global-shortcuts-test.qml" "$staged"

out="$(QT_LOGGING_RULES="qml=true" timeout 120 quickshell -p "$staged" 2>&1 || true)"
printf '%s\n' "$out" | grep -E "PASS|FAIL|passed=" || true

if ! grep -q "passed=" <<<"$out"; then
    printf '%s\n' "$out" | tail -20
    echo "FAIL  the harness never reached its summary"
    exit 1
fi
n="$(printf '%s\n' "$out" | grep -o 'failed=[0-9]*' | tail -1 | grep -o '[0-9]*')"
[ "$n" = "0" ]
