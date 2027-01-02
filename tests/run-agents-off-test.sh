#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-agents-off-test.sh — the switch for agent features (Settings → Misc →
#  Agent features, SettingsService.agentsEnabled).
#
#    live    tests/agents-off-test.qml: off by default, turned on, turned off
#            again, in one running shell: tabs, settings pages, search,
#            shortcuts, IPC, push to talk, and no timer or process while off
#    shell   the real shell, started without the setting and then with it saved
#            on: what `qs ipc call` answers, the pages it lists, and which
#            `rime` commands it ran
#
#  The `rime` here is a fake on PATH that logs every call. The agent runtime's
#  directory exists in the private XDG_RUNTIME_DIR, so a polling AgentService
#  would run it.
#
#      ./tests/run-agents-off-test.sh
#
#  Skips (status 0) without quickshell or labwc.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"

headless_require quickshell labwc

staged="$root/.agents-off-test.qml"
qs_pid=""
stop_shell() {
    [ -n "$qs_pid" ] || return 0
    kill "$qs_pid" 2>/dev/null
    wait "$qs_pid" 2>/dev/null
    qs_pid=""
}
cleanup() { stop_shell; rm -f "$staged"; headless_cleanup; }
trap cleanup EXIT INT TERM

headless_begin
headless_classic
export RIME_LOG="$HEADLESS_W/rime.log"; : > "$RIME_LOG"
rm -f "$HEADLESS_W/bin/rime" "$HEADLESS_W/bin/parecord"
cat > "$HEADLESS_W/bin/rime" <<'FAKE'
#!/bin/sh
echo "rime $*" >> "$RIME_LOG"
case "$*" in
    "agent list --all --json")
        echo '[{"id":7,"agent":"claude","program":"claude","args":[],"cwd":"/tmp/proj","project_name":"proj","state":"working","started":1,"last_activity":1,"exit_code":null,"exit_signal":null}]' ;;
    "request pending --json") echo '[]' ;;
    "host list --json") echo '{"hosts":[]}' ;;
    *) exit 1 ;;
esac
FAKE
printf '#!/bin/sh\nexec sleep 60\n' > "$HEADLESS_W/bin/parecord"
chmod +x "$HEADLESS_W/bin/rime" "$HEADLESS_W/bin/parecord"
mkdir -p "$XDG_RUNTIME_DIR/rime-agentd"

headless_start labwc || exit 0

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

echo "── live ──"
cp "$here/agents-off-test.qml" "$staged"
log="$HEADLESS_W/live.log"
QT_LOGGING_RULES="qml=true" timeout 90 quickshell -p "$staged" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' >"$log"
grep -oE '(PASS|FAIL)  .*' "$log" | sed 's/^/  /'
grep -E 'TypeError|ReferenceError|is not a type|Cannot assign' "$log" | sort -u | head -10
summary="$(grep -o 'passed=[0-9]* failed=[0-9]*' "$log" | tail -1)"
if [ -z "$summary" ]; then
    tail -30 "$log"
    bad "the live test did not run to completion"
else
    p="${summary#passed=}"; pass=$((pass + ${p%% *})); fail=$((fail + ${summary##*failed=}))
fi

settings="$HOME/.config/rime-shell/src/user_data/settings.json"
ipc() { quickshell -p "$root/shell.qml" ipc call "$@" 2>&1; }
agent_calls() { grep -cE '^rime (agent|request|host list|remote computers (agents|peek))' "$RIME_LOG"; }
start_shell() {
    : > "$RIME_LOG"
    quickshell -p "$root/shell.qml" >"$HEADLESS_W/shell.log" 2>&1 &
    qs_pid=$!
    for _ in $(seq 1 120); do
        grep -q "SettingsService: loaded settings" "$HEADLESS_W/shell.log" && { sleep 2; return 0; }
        sleep 0.25
    done
    tail -20 "$HEADLESS_W/shell.log"
    bad "the shell did not load"
    return 1
}
is_off() { case "$(ipc "$@")" in "agent features are off"*) return 0 ;; esac; return 1; }

echo "── shell, no setting saved ──"
headless_classic
if start_shell; then
    for c in "dashboard-agents toggle" "agent-help toggle" "agent-help open start" "agent-help state" \
             "voice-ptt toggle" "voice-ptt state"; do
        # shellcheck disable=SC2086  # a target and its arguments
        is_off $c && ok "$c answers that agent features are off" || bad "$c answered: $(ipc $c)"
    done
    case " $(ipc nexus pages) " in *" agents "*) bad "nexus pages lists agents" ;; *) ok "nexus pages has no agents" ;; esac
    case "$(ipc nexus open agents)" in "unknown page"*) ok "Settings does not open at agents" ;; *) bad "nexus open agents was accepted" ;; esac
    ipc dashboard-home toggle >/dev/null; sleep 4
    n="$(agent_calls)"
    [ "$n" = 0 ] && ok "with the Dashboard open, the shell ran no agent command" \
        || bad "the shell ran $n agent commands: $(sort "$RIME_LOG" | uniq -c | tr -s ' ' | tr '\n' ';')"
    stop_shell
fi

echo "── shell, saved on ──"
printf '{"barStyle":"classic","lookVersion":1,"agentsEnabled":true}' > "$settings"
if start_shell; then
    is_off dashboard-agents toggle && bad "dashboard-agents still answers that they are off" \
        || ok "a saved setting is read back: dashboard-agents opens the page"
    case " $(ipc nexus pages) " in *" agents "*) ok "nexus pages lists agents" ;; *) bad "nexus pages has no agents" ;; esac
    for _ in $(seq 1 40); do grep -q '^rime agent list' "$RIME_LOG" && break; sleep 0.25; done
    grep -q '^rime agent list' "$RIME_LOG" && ok "and the sessions are read" || bad "rime agent list never ran"
    stop_shell
fi

echo "RESULT: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
