#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-agent-service-idle-test.sh — AgentService runs `rime agent list` and
#  `rime request pending` only once the agent runtime has started in this
#  session. See tests/agent-service-idle-test.qml for the cases.
#
#  The `rime` here is a fake on PATH that logs every call and answers as the
#  real CLI does: `[]` when $XDG_RUNTIME_DIR/rime-agentd/control.sock is a
#  socket, "not running" and exit 1 when it is not. XDG_RUNTIME_DIR is the
#  harness's private one, so the developer's own runtime is never reached.
#
#      ./tests/run-agent-service-idle-test.sh
#
#  Skips (status 0) without quickshell, labwc or python3.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"

headless_require quickshell labwc python3

# Quickshell resolves imports only inside the config's own folder, so the test
# runs from a copy at the repository root, where src/ is inside it.
staged="$root/.agent-service-idle-test.qml"
sed -e 's#"\.\./src/components"#"src/components"#' -e 's#"\.\./src/services"#"src/services"#' \
    "$here/agent-service-idle-test.qml" >"$staged"

cleanup() { rm -f "$staged"; headless_cleanup; }
trap cleanup EXIT INT TERM

headless_begin
export RIME_LOG="$HEADLESS_W/rime.log"; : > "$RIME_LOG"
rm -f "$HEADLESS_W/bin/rime"
cat > "$HEADLESS_W/bin/rime" <<'FAKE'
#!/bin/sh
echo "rime $*" >> "$RIME_LOG"
if [ -S "$XDG_RUNTIME_DIR/rime-agentd/control.sock" ]; then echo "[]"; exit 0; fi
echo "the agent runtime is not running" >&2
exit 1
FAKE
chmod +x "$HEADLESS_W/bin/rime"

headless_start labwc || exit 0

log="$HEADLESS_W/shell.log"
QT_LOGGING_RULES="qml=true" timeout 90 quickshell -p "$staged" >"$log" 2>&1
plain="$(sed 's/\x1b\[[0-9;]*m//g' "$log")"

grep -oE '(PASS|FAIL)  .*' <<<"$plain" | sed 's/^/  /'
summary="$(grep -o 'passed=[0-9]* failed=[0-9]*' <<<"$plain" | tail -1)"
if [ -z "$summary" ]; then
    tail -30 <<<"$plain"
    echo "RESULT: the test did not run to completion"
    exit 1
fi
echo "  rime was asked: $(sort "$RIME_LOG" | uniq -c | tr -s ' ' | tr '\n' ';')"
echo "RESULT: $summary"
[ "${summary##*failed=}" -eq 0 ]
