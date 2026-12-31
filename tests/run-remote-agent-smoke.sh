#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  Functional smoke test for §20's remote agent status (P2 phase 9.3).
#
#  Loading the shell proves the QML compiles. It does NOT prove this works, for
#  the same reason run-agent-center-smoke.sh gives: the Agent Center is lazily
#  built, so a broken binding inside it ships silently until somebody opens the
#  tab — and a section with no registered devices exercises only the path where
#  it does not exist, which was always going to work.
#
#  So this stands up FOUR fixture devices covering all four dispositions, and
#  then measures three things the design claims:
#
#      1. only devices a probe has shown to have the agent runtime are queried
#         — an unprobed device costs zero ssh connections
#      2. closing the page stops the queries COMPLETELY, not "slows them down"
#      3. tabbing in and out repeatedly does not open a connection per toggle
#
#  ── How the remote side is faked, and what is real ──────────────────────────
#
#  `rime host` does not exist in every rime-os checkout (it lands on the P2
#  branch), and `rime host run` execs real ssh to a real machine, which a test
#  cannot have. So a shim `rime` goes first on PATH. It implements exactly two
#  things and delegates everything else to the real binary by absolute path:
#
#      host list --json   prints the fixture registry
#      host run N -- ...  katana → runs the argv against the REAL local runtime
#                         laptop → exits 255, which is what ssh returns when it
#                                  cannot get there
#
#  Everything the shell then parses as "the desktop's sessions" is genuine
#  SessionInfo JSON produced by a real rime-agentd from real sessions — not a
#  hand-written fixture of what a session might look like. The registry JSON is
#  the one hand-written part, and its shape is transcribed from the OS side's
#  own serialiser rather than imagined: rimed/rime/src/host.rs builds that
#  object in its `HostCmd::List { json: true }` arm and rimed-core/src/host.rs
#  declares which HostCaps keys are omitted when absent. Read on the rime-os
#  branch `p2/base` at commit 77cbf68.
#
#  The shim records every invocation with one argument per tab, which is also
#  how the argv-boundary assertion is made: `rime host run` must receive the
#  remote command as separate arguments, because that is the whole reason the
#  shell calls `rime host run` instead of building an ssh line itself.
#
#  ── What this does NOT verify ───────────────────────────────────────────────
#
#  It does not look at pixels. "The rows rendered correctly" is asserted only
#  as "every delegate was instantiated against real records and nothing errored
#  or warned", which is the same bar run-agent-center-smoke.sh sets.
#
#  ISOLATION. The daemon runs with its own XDG_RUNTIME_DIR, XDG_STATE_HOME,
#  XDG_CONFIG_HOME and HOME, so the developer's own sessions and their real
#  ~/.config/rime/hosts.toml are never read or written.
#
#  The runtime dir used to be the session's own, mirrored in with symlinks so
#  the shell could reach the compositor socket — which meant the shell under
#  test drew on the developer's desktop, and a bug in the exclusion list would
#  have pointed it at the live rime-agentd and the sessions somebody had open.
#  It now takes a headless labwc from tests/lib/headless.sh instead, and nothing
#  is mirrored in at all.
#
#  Skips cleanly without a compositor to host one, or without the runtime built.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
osroot="${RIME_OS_ROOT:-$(cd "$root/../rime-os" 2>/dev/null && pwd)}"

pass=0
fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }
# want <description> <command...>. Deliberately not `cmd; check $?`: ShellCheck
# SC2319 is right that a $? read after a `[ ]` is a trap waiting for someone to
# insert a line between them. Same convention as check-compositor-backends.sh.
want() { local desc="$1"; shift; if "$@"; then ok "$desc"; else bad "$desc"; fi; }

. "$here/lib/headless.sh"

headless_require quickshell
[[ -n "$osroot" && -d "$osroot/rimed" ]] || { echo "SKIP: rime-os checkout not found (set RIME_OS_ROOT)"; exit 0; }

BIN="$osroot/rimed/target/debug"
if [[ ! -x "$BIN/rime-agentd" || ! -x "$BIN/rime" ]]; then
    echo "building the runtime..."
    cargo build --manifest-path "$osroot/rimed/Cargo.toml" \
        --bin rime-agentd --bin rime >/dev/null 2>&1 \
        || { echo "SKIP: cannot build the agent runtime"; exit 0; }
fi
REAL_RIME="$BIN/rime"

W="$(mktemp -d)"
log="$W/shell.log"
qs_pid=""
daemon_pid=""
cleanup() {
    [[ -n "$qs_pid" ]]     && kill "$qs_pid" 2>/dev/null
    [[ -n "$daemon_pid" ]] && kill "$daemon_pid" 2>/dev/null
    sleep 0.3
    [[ -n "$daemon_pid" ]] && kill -9 "$daemon_pid" 2>/dev/null
    rm -rf "$W"
    headless_cleanup
    return 0
}
trap cleanup EXIT INT TERM

# ── an isolated runtime, on a compositor of its own ──────────────────────────
# The library owns XDG_RUNTIME_DIR, XDG_STATE_HOME, XDG_CONFIG_HOME and HOME,
# so the daemon started below writes into the same sandbox the shell reads.
headless_begin
# The fixture project is a real git repository, because a session records the
# branch it was started on.
headless_unstub git
headless_start || exit 0
# Agent features are off by default; this is about them.
printf '{"agentsEnabled":true}' > "$HOME/.config/rime-shell/src/user_data/settings.json"

"$BIN/rime-agentd" > "$W/agentd.log" 2>&1 &
daemon_pid=$!
for _ in $(seq 1 50); do
    [[ -S "$XDG_RUNTIME_DIR/rime-agentd/control.sock" ]] && break
    sleep 0.1
done
[[ -S "$XDG_RUNTIME_DIR/rime-agentd/control.sock" ]] || {
    echo "FAIL: the agent runtime never came up"; tail -10 "$W/agentd.log"; exit 1; }

# ── real sessions, so the "remote" device answers with real records ──────────
mkdir -p "$W/proj"
git -C "$W/proj" init -q 2>/dev/null
git -C "$W/proj" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init 2>/dev/null

"$REAL_RIME" agent run --agent generic --sandbox unrestricted --cwd "$W/proj" -d \
    -- /bin/sh -c 'sleep 600' >/dev/null 2>&1
"$REAL_RIME" agent run --agent generic --sandbox unrestricted --cwd "$W/proj" -d \
    -- /bin/sh -c 'exit 3' >/dev/null 2>&1
sleep 1
sessions="$("$REAL_RIME" agent list --all --json 2>/dev/null | grep -c '"id"')"
echo "fixture: ${sessions} real session(s) behind the fake remote"
[[ "$sessions" -ge 2 ]] || { echo "FAIL: the fixture sessions were not created"; exit 1; }

# ── the fixture registry ─────────────────────────────────────────────────────
# Four devices, one per disposition the design distinguishes.
export RIME_SMOKE_FIXTURE="$W/hosts.json"
cat > "$RIME_SMOKE_FIXTURE" <<'JSON'
{
  "katana": {
    "ssh": "katana",
    "port": null,
    "note": "build box",
    "caps": {
      "probed_at": 4000000000,
      "rime_version": "0.1.0",
      "variant": "daily",
      "cpus": 20,
      "memory_mib": 63488,
      "gpus": ["NVIDIA GeForce RTX 3070 Mobile"],
      "accel": ["cuda", "vulkan"],
      "agentd": true,
      "ai": true,
      "podman": true
    }
  },
  "laptop": {
    "ssh": "andre@10.0.0.5",
    "port": 2222,
    "note": null,
    "caps": {
      "probed_at": 4000000000,
      "rime_version": "0.1.0",
      "variant": "daily",
      "cpus": 8,
      "memory_mib": 16384,
      "agentd": true,
      "ai": false,
      "podman": true
    }
  },
  "fileserver": {
    "ssh": "fileserver",
    "port": null,
    "note": "no rime on it",
    "caps": {
      "probed_at": 4000000000,
      "os": "Fedora Linux 43",
      "cpus": 4,
      "memory_mib": 8192,
      "agentd": false,
      "ai": false,
      "podman": true
    }
  },
  "newbox": { "ssh": "newbox", "port": null, "note": null, "caps": null }
}
JSON

# ── the shim ─────────────────────────────────────────────────────────────────
export RIME_SMOKE_CALLS="$W/calls.log"
export RIME_SMOKE_REAL="$REAL_RIME"
: > "$RIME_SMOKE_CALLS"

mkdir -p "$W/bin"
cat > "$W/bin/rime" <<'SHIM'
#!/usr/bin/env bash
# One line per invocation, one argument per tab. The tabs are what lets the
# argv-boundary assertion be made at all: `ssh host a b c` joins its remote
# arguments with spaces, which is the bug `rime host run` exists to avoid, so a
# log that also joined them could not tell the two apart.
#
# ONE write per invocation. Two printfs per argument interleaved when the
# shell ran two of these at once (AgentService's `agent list` beside the
# registry read): the log held "agent list --all --json host list --json" on
# one line, the registry read did not start a line, and "opening the page
# reads the registry" failed on a run that had read it. A single short
# O_APPEND write lands whole.
line="$(printf '%s\t' "$@")"
printf '%s\n' "$line" >> "$RIME_SMOKE_CALLS"

if [[ "${1:-}" == "host" && "${2:-}" == "list" ]]; then
    cat "$RIME_SMOKE_FIXTURE"
    exit 0
fi

if [[ "${1:-}" == "host" && "${2:-}" == "run" ]]; then
    name="${3:-}"
    shift 3 || true
    [[ "${1:-}" == "--" ]] && shift
    case "$name" in
        katana)
            # Reachable: run the argv against the real local runtime, so what
            # comes back is genuine SessionInfo JSON.
            #
            # argv[0] is `rime` — the name the command has on the FAR side —
            # and it is rewritten to the real binary's absolute path rather
            # than exec'd as-is. `exec "$@"` would find this shim again on
            # PATH and recurse; `exec "$REAL" "$@"` would run
            # `rime rime agent list`. The rewrite keeps every later argument
            # exactly where it was, which is what the boundary assertion below
            # is checking.
            cmd=("$@")
            [[ "${cmd[0]:-}" == "rime" ]] && cmd[0]="$RIME_SMOKE_REAL"
            exec "${cmd[@]}" ;;
        laptop)
            # ssh's own exit code for "could not get there". A laptop off the
            # LAN is the normal case, not an error case.
            exit 255 ;;
        *)
            exit 255 ;;
    esac
fi

exec "$RIME_SMOKE_REAL" "$@"
SHIM
chmod +x "$W/bin/rime"
export PATH="$W/bin:$BIN:$PATH"

# ── the shell ────────────────────────────────────────────────────────────────
quickshell -p "$root/shell.qml" >"$log" 2>&1 &
qs_pid=$!
for _ in $(seq 1 60); do
    grep -q "Configuration Loaded" "$log" && break
    sleep 0.25
done
grep -q "Configuration Loaded" "$log" || {
    echo "FAIL: the shell never loaded"; tail -20 "$log"; exit 1; }

toggle() { quickshell -p "$root/shell.qml" ipc call dashboard-agents toggle >/dev/null 2>&1; }
runs()   { grep -c $'^host\trun\t' "$RIME_SMOKE_CALLS"; }
lists()  { grep -c $'^host\tlist\t' "$RIME_SMOKE_CALLS"; }
runs_to() { grep -c "^host"$'\t'"run"$'\t'"$1"$'\t' "$RIME_SMOKE_CALLS"; }

# Nothing may have been queried before the page was ever opened. The service is
# a lazily constructed singleton, so this also asserts that merely loading the
# shell does not construct it.
want "no device is queried before the page is opened" test "$(runs)" -eq 0
want "the registry is not even read before the page is opened" test "$(lists)" -eq 0

# ── phase 1: one sweep ───────────────────────────────────────────────────────
toggle
rc=$?
[[ "$rc" -eq 0 ]] || { echo "FAIL: IPC call to dashboard-agents failed (rc=$rc)"; exit 1; }
sleep 4
toggle
sleep 0.6

p1_lists="$(lists)"
p1_runs="$(runs)"
echo "phase 1: ${p1_lists} registry read(s), ${p1_runs} device quer(ies)"

want "opening the page reads the registry"            test "$p1_lists" -ge 1
want "the device with a proven runtime is queried"    test "$(runs_to katana)" -ge 1
want "a second device with a proven runtime is too"   test "$(runs_to laptop)" -ge 1

# THE "do not invent capability" ASSERTION.
#
# fileserver was probed and reported agentd=false: known, so it is not asked.
# newbox has caps=null: nothing is known about it, and guessing would cost an
# 8-second ssh timeout per sweep to discover something `rime host probe`
# answers properly and once. Neither may be queried.
want "a device known NOT to have the runtime is never queried" \
    test "$(runs_to fileserver)" -eq 0
want "a device that has NEVER been probed is never queried" \
    test "$(runs_to newbox)" -eq 0

# The argv boundaries survive. This is the reason the shell calls
# `rime host run <name> -- <argv…>` rather than assembling an ssh command line.
# Built with $'\t' rather than typed as literal tabs: a literal tab in a
# source file is one editor away from becoming spaces, and this assertion
# is entirely about the difference between a tab and a space.
#
# The far side's CLI is resolved over there (rime, or apex on a device that
# has not taken the Rime update), so the remote argv is `sh -c <script> sh`
# and then the verbs, each its own argument: the script is a constant and the
# verbs reach it as "$@". The shim runs that argv locally, so the katana query
# going through it and still returning real sessions is the proof it works.
T=$'\t'
expected_head="host${T}run${T}katana${T}--${T}sh${T}-c${T}"
expected_tail="${T}sh${T}agent${T}list${T}--all${T}--json${T}"
katana_call="$(grep -F "$expected_head" "$RIME_SMOKE_CALLS" | head -1)"
want "the remote argv arrives as separate arguments" \
    test -n "$katana_call" -a "${katana_call%"$expected_tail"}" != "$katana_call"
want "  and the far side runs rime first, then apex" \
    grep -qF 'if command -v rime >/dev/null 2>&1; then exec rime "$@"; fi; if command -v apex' "$RIME_SMOKE_CALLS"

# The page must have actually READ the remote, not merely rendered without
# complaint. A section that never queried anything produces no errors at all
# and would otherwise pass.
seen="$(grep -o 'RemoteAgentService: [0-9]* host(s), [0-9]* with the agent runtime, [0-9]* reachable, [0-9]* remote session(s)' "$log" | head -1)"
if [[ -z "$seen" ]]; then
    bad "the page announced no sweep at all"
else
    ok "the page announced its sweep"
    echo "        observed: $seen"
    read -r n_hosts n_rt n_reach n_sess <<<"$(printf '%s' "$seen" | grep -oE '[0-9]+' | tr '\n' ' ')"
    want "all four registered devices were seen"       test "$n_hosts" -eq 4
    want "exactly two have a proven agent runtime"     test "$n_rt" -eq 2
    want "exactly one answered"                        test "$n_reach" -eq 1
    want "the answering device's real sessions arrived" test "$n_sess" -ge 2
fi

# ── phase 2: refcount churn must not be one connection per toggle ───────────
# AgentService refreshes on every refCount>0 transition, which is right for a
# local subprocess and a defect for an ssh. Six toggles inside the anti-churn
# window must not produce six sweeps.
before_lists="$(lists)"
before_runs="$(runs)"
for _ in 1 2 3; do toggle; sleep 0.15; toggle; sleep 0.15; done
sleep 1.2
churn_lists=$(( $(lists) - before_lists ))
churn_runs=$(( $(runs) - before_runs ))
echo "phase 2: 6 toggles added ${churn_lists} registry read(s) and ${churn_runs} device quer(ies)"
want "six rapid toggles do not sweep six times" test "$churn_lists" -le 2
want "six rapid toggles do not query per toggle" test "$churn_runs" -le 4

# ── phase 3: idle is zero, measured ─────────────────────────────────────────
# The page is closed. The sweep interval is 15 s, so a window comfortably
# longer than that must add nothing at all. This is the assertion the whole
# service is shaped around, and it is a measurement rather than a code review.
idle_lists="$(lists)"
idle_runs="$(runs)"
echo "phase 3: waiting 22s with the page closed (sweep interval is 15s)..."
sleep 22
after_lists="$(lists)"
after_runs="$(runs)"
echo "phase 3: registry reads ${idle_lists} → ${after_lists}, device queries ${idle_runs} → ${after_runs}"
want "no device is queried while nobody is looking" test "$after_runs" -eq "$idle_runs"
want "the registry is not even read while nobody is looking" \
    test "$after_lists" -eq "$idle_lists"

# ── the shell stayed clean throughout ───────────────────────────────────────
kill "$qs_pid" 2>/dev/null
qs_pid=""
sleep 0.5

echo "--- diagnostics ---"
# PipeWire is in here for the reason tests/run-popup-smoke.sh spells out: its
# socket lives in the session's runtime dir, this run deliberately has its own,
# and bridging the real one in would give the shell under test a route to the
# audio of whoever is logged in. No remote-agent row is audio-gated.
noise='qt.qpa.wayland.textinput|Could not register notification server|Registration will be attempted|Failed to connect pipewire context'
grep -E "ERROR|WARN" "$log" | grep -vE "$noise" | sort -u | head -20
errors="$(grep -E 'ERROR' "$log" | grep -cvE "$noise")"
echo "--- ERROR count: $errors ---"
want "no runtime errors while the remote rows were built" test "$errors" -eq 0

echo
echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
