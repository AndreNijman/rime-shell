#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-home-cards-test.sh — the Dashboard Home's cards in a real window on a
#  headless compositor. See tests/home-cards-test.qml for what is asserted.
#
#      ./tests/run-home-cards-test.sh
#
#  Skips (status 0) without quickshell or labwc.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"

headless_require quickshell labwc

# Quickshell resolves imports only inside the config's own folder, so the test
# runs from a copy at the repository root, where src/ is inside it.
staged="$root/.home-cards-test.qml"
sed 's#"\.\./src/services/home"#"src/services/home"#' "$here/home-cards-test.qml" >"$staged"

cleanup() { rm -f "$staged"; headless_cleanup; }
trap cleanup EXIT INT TERM

UPTIME_BIN="$(command -v uptime || true)"
headless_begin

# Every `uptime` reached through PATH is logged: the profile card used to run
# one through `bash -c` every minute, and must run none. The test's own
# reference pipeline calls the real binary by its absolute path ($UPTIME_BIN).
UPTIME_LOG="$HEADLESS_W/uptime.log"; : > "$UPTIME_LOG"
cat > "$HEADLESS_W/bin/uptime" <<FAKE
#!/bin/sh
echo "uptime \$*" >> "$UPTIME_LOG"
exec "${UPTIME_BIN:-/bin/false}" "\$@"
FAKE
chmod +x "$HEADLESS_W/bin/uptime"
export UPTIME_BIN HOME_CARDS_UPTIME_TABLE="$here/fixtures/uptime-p-procps-4.0.6.txt"

headless_start labwc || exit 0

log="$HEADLESS_W/shell.log"
QT_LOGGING_RULES="qml=true" timeout 90 quickshell -p "$staged" >"$log" 2>&1
plain="$(sed 's/\x1b\[[0-9;]*m//g' "$log")"

grep -oE '(PASS|FAIL)  .*' <<<"$plain" | sed 's/^/  /'

errors="$(grep -E 'ReferenceError|TypeError|is not defined' <<<"$plain" | grep -v 'home-cards-test' || true)"
extra_fail=0
if [ -n "$errors" ]; then
    echo "  FAIL  the cards logged script errors: $(head -3 <<<"$errors" | tr '\n' '|')"
    extra_fail=1
else
    echo "  PASS  the cards logged no script error"
fi

grep -oE 'NOTE  .*' <<<"$plain" | sed 's/^/  /'
if [ -s "$UPTIME_LOG" ]; then
    echo "  FAIL  the cards ran uptime $(wc -l < "$UPTIME_LOG") time(s)"
    extra_fail=$((extra_fail + 1))
else
    echo "  PASS  the cards ran no uptime process"
fi

summary="$(grep -o 'passed=[0-9]* failed=[0-9]*' <<<"$plain" | tail -1)"
if [ -z "$summary" ]; then
    tail -30 <<<"$plain"
    echo "RESULT: the test did not run to completion"
    exit 1
fi
p="${summary#passed=}"; p="${p%% *}"
f="${summary##*failed=}"
echo "RESULT: $((p + 2 - extra_fail)) passed, $((f + extra_fail)) failed"
[ "$f" -eq 0 ] && [ "$extra_fail" -eq 0 ]
