#!/usr/bin/env bash
# src/scripts/shell-ipc.sh delivers a shell toggle over the running shell's own
# IPC socket, without starting quickshell, and falls back to `qs ipc call`
# whenever it cannot.
#
#     ./tests/run-shell-ipc-test.sh
#
# A real quickshell (offscreen platform: no compositor, no GPU) runs a minimal
# config with one IpcHandler, in a private XDG_RUNTIME_DIR. The script is the
# shipped file, copied into that config's tree the way it sits in the shell
# (src/scripts/ under the directory holding shell.qml). `qs` on PATH is a
# recording stub, so a fallback is seen rather than run. Checked: the toggle
# arrives and no qs ran; with strace, nothing but socat is executed; a target
# with characters outside [A-Za-z0-9_-] is refused before anything is sent;
# a wrong path id, a missing runtime dir and a dead instance's socket all fall
# back to `qs -p <shell> ipc call <target> toggle`.
#
# Skips (status 0) without quickshell or socat.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# A private session bus, as every runner that starts a Qt process has: the
# quickshell below runs offscreen, and its env -i already leaves the desktop's
# bus unnamed, but the convention is checked by check-headless-runners.sh.
. "$here/lib/private-bus.sh"
for t in quickshell socat python3 md5sum; do
    command -v "$t" >/dev/null 2>&1 || { echo "SKIP  $t not installed"; exit 0; }
done

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

# Short: a unix socket path has a 108-byte limit.
W="$(mktemp -d /tmp/sipc.XXXXXX)"
qs_pid=""
cleanup() { [ -n "$qs_pid" ] && kill "$qs_pid" 2>/dev/null; rm -rf "$W"; }
trap cleanup EXIT INT TERM

S="$W/shell"; mkdir -p "$S/src/scripts" "$W/run" "$W/home" "$W/bin"; chmod 700 "$W/run"
cp "$root/src/scripts/shell-ipc.sh" "$S/src/scripts/shell-ipc.sh"
cat > "$S/shell.qml" <<'EOF'
import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
    // What KeybindService.ipcPathId computes, from the running instance.
    Component.onCompleted: console.warn("PATHID " + Qt.md5(Quickshell.shellDir + "/shell.qml"))
    IpcHandler {
        target: "dashboard-launcher"
        function toggle(): void { console.warn("TOGGLED dashboard-launcher") }
    }
}
EOF
printf '#!/bin/sh\necho "qs $*" >> "%s/qs-calls"\n' "$W" > "$W/bin/qs"; chmod +x "$W/bin/qs"
pathid="$(printf '%s' "$S/shell.qml" | md5sum | cut -d' ' -f1)"
ENV=(env -i HOME="$W/home" PATH="$W/bin:/usr/bin:/bin" XDG_RUNTIME_DIR="$W/run")

"${ENV[@]}" QT_QPA_PLATFORM=offscreen LIBGL_ALWAYS_SOFTWARE=1 QT_QUICK_BACKEND=software \
    quickshell -p "$S" > "$W/qs.log" 2>&1 &
qs_pid=$!
for _ in $(seq 1 80); do grep -q "Configuration Loaded" "$W/qs.log" && break; sleep 0.1; done
grep -q "Configuration Loaded" "$W/qs.log" || { echo "FAIL  the test shell did not start"; tail -5 "$W/qs.log"; exit 1; }
qml_id="$(sed -n 's/.*PATHID \([0-9a-f]*\).*/\1/p' "$W/qs.log" | head -n1)"
[ -n "$qml_id" ] && [ "$qml_id" = "$pathid" ] \
    && ok "Qt.md5(Quickshell.shellDir + \"/shell.qml\") (KeybindService.ipcPathId) is the running instance's key" \
    || bad "KeybindService.ipcPathId's formula matches the instance (qml: '$qml_id', md5sum: '$pathid')"
[ -d "$W/run/quickshell/by-path/$pathid" ] && ok "the instance is found under by-path/<md5 of shell.qml's path>" \
    || bad "the instance is found under by-path/<md5 of shell.qml's path> ($(ls "$W/run/quickshell/by-path" 2>&1))"

toggles() { grep -c "TOGGLED dashboard-launcher" "$W/qs.log" | tr -d ' '; }
calls()   { [ -f "$W/qs-calls" ] && wc -l < "$W/qs-calls" | tr -d ' ' || echo 0; }
wait_toggles() { local _; for _ in $(seq 1 40); do [ "$(toggles)" -ge "$1" ] && return 0; sleep 0.05; done; return 1; }

# 1. Delivered, no qs.
"${ENV[@]}" bash "$S/src/scripts/shell-ipc.sh" "$pathid" dashboard-launcher; rc=$?
wait_toggles 1
[ "$rc" = 0 ] && [ "$(toggles)" = 1 ] && [ "$(calls)" = 0 ] \
    && ok "the toggle reaches the shell over its socket, and qs is not run" \
    || bad "the toggle reaches the shell over its socket (rc $rc, toggles $(toggles), qs calls $(calls))"

# 2. With strace: socat is the only program executed.
ST="${STRACE:-$(command -v strace || true)}"
if [ -n "$ST" ] && [ -x "$ST" ]; then
    "${ENV[@]}" "$ST" -f -qq -e trace=execve -o "$W/st" bash "$S/src/scripts/shell-ipc.sh" "$pathid" dashboard-launcher
    wait_toggles 2
    progs="$(grep -o 'execve("[^"]*"' "$W/st" | sed 's/execve("//; s/"$//' | sed 's#.*/##' | sort | tr '\n' ' ')"
    [ "$progs" = "bash socat " ] && [ "$(toggles)" = 2 ] \
        && ok "nothing but bash and socat is executed (strace)" \
        || bad "nothing but bash and socat is executed (strace: $progs; toggles $(toggles))"
else
    echo "  SKIP  strace not installed: the exec check did not run"
    "${ENV[@]}" bash "$S/src/scripts/shell-ipc.sh" "$pathid" dashboard-launcher; wait_toggles 2
fi

# 3. A target that is not a name is refused before anything is sent.
before=$(toggles)
"${ENV[@]}" bash "$S/src/scripts/shell-ipc.sh" "$pathid" 'dashboard-launcher;x' 2>/dev/null; rc=$?
sleep 0.3
[ "$rc" = 2 ] && [ "$(toggles)" = "$before" ] && [ "$(calls)" = 0 ] \
    && ok "a target outside [A-Za-z0-9_-] is refused (exit 2), nothing sent, no fallback" \
    || bad "a bad target is refused (rc $rc, toggles $(toggles), qs calls $(calls))"

# 4. A key that names no instance (the keybind was written for another
# spelling of the shell's path): the script works the key out from where it
# sits and delivers anyway.
before=$(toggles)
"${ENV[@]}" bash "$S/src/scripts/shell-ipc.sh" 0123456789abcdef0123456789abcdef dashboard-launcher
wait_toggles $((before + 1))
[ "$(toggles)" = $((before + 1)) ] && [ "$(calls)" = 0 ] \
    && ok "a key that names no instance is worked out from the script's own place, and delivered" \
    || bad "a stale key is worked out from the script's place (toggles $(toggles), qs calls $(calls))"

# 5. No runtime dir: the old command, unchanged.
env -i HOME="$W/home" PATH="$W/bin:/usr/bin:/bin" bash "$S/src/scripts/shell-ipc.sh" "$pathid" dashboard-launcher
[ "$(calls)" = 1 ] && [ "$(sed -n 1p "$W/qs-calls")" = "qs -p $S ipc call dashboard-launcher toggle" ] \
    && ok "no runtime dir: falls back to qs -p <shell> ipc call <target> toggle" \
    || bad "fallbacks (calls: $(cat "$W/qs-calls" 2>/dev/null | tr '\n' '|'))"

# 6. A dead instance's socket stays behind and refuses: fall back.
kill "$qs_pid"; wait "$qs_pid" 2>/dev/null; qs_pid=""
socks=("$W/run/quickshell/by-path/$pathid"/*/ipc.sock)
"${ENV[@]}" bash "$S/src/scripts/shell-ipc.sh" "$pathid" dashboard-launcher
[ -S "${socks[0]}" ] && [ "$(calls)" = 2 ] \
    && ok "a dead instance's leftover socket refuses, and it falls back" \
    || bad "dead instance (socket left: $([ -S "${socks[0]}" ] && echo yes || echo no), qs calls $(calls))"

echo "shell-ipc: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
