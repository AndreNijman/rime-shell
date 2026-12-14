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

headless_begin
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
