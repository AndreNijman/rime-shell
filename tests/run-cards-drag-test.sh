#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-cards-drag-test.sh: the new top bars' workspace view on niri's protocol,
#  with real pointer and key events (tests/cards-drag-test.qml).
#
#  The compositor on screen is a private headless labwc; the one the shell talks
#  to is tests/lib/fake-niri.py. This output's workspaces, windows by column and
#  size, a drag that stays under the pointer and is sent where it is shown, once;
#  Escape, a drop beside it and a window niri will not move all go home.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
BAR_WTYPE="$(command -v wtype)" || { echo "SKIP: wtype is not installed"; exit 0; }
BAR_PYTHON="$(command -v python3)"; BAR_POINTER="$bar_here/lib/vpointer.py"
export BAR_WTYPE BAR_PYTHON BAR_POINTER
bar_begin cards-drag
export NIRI_SOCKET="$HEADLESS_W/niri.sock" NIRI_LOG="$HEADLESS_W/niri.log" XDG_CURRENT_DESKTOP=niri
niri_pid=""
# `niri msg action NAME [--id] N`, as the shell also calls it: the same request.
rm -f "$HEADLESS_W/bin/niri"
cat > "$HEADLESS_W/bin/niri" <<'PY'
#!/usr/bin/env python3
import json, os, socket, sys
name, rest = sys.argv[3], [a for a in sys.argv[4:] if a != "--id"]
key = "".join(p.capitalize() for p in name.split("-"))
args = {"reference": {"Index": int(rest[0])}} if key == "FocusWorkspace" else {"id": int(rest[0])} if rest else {}
s = socket.socket(socket.AF_UNIX); s.connect(os.environ["NIRI_SOCKET"])
s.sendall((json.dumps({"Action": {key: args}}) + "\n").encode()); s.recv(100)
PY
chmod +x "$HEADLESS_W/bin/niri"
bar_stage() {      # a fresh niri for every run
    [ -n "$niri_pid" ] && kill "$niri_pid" 2>/dev/null
    : > "$NIRI_LOG"; rm -f "$NIRI_SOCKET"
    python3 "$bar_here/lib/fake-niri.py" "$NIRI_SOCKET" "$NIRI_LOG" & niri_pid=$!
    for _ in $(seq 50); do [ -S "$NIRI_SOCKET" ] && break; sleep 0.1; done
}
trap 'kill "$niri_pid" 2>/dev/null; bar_cleanup' EXIT INT TERM
bar_shipped 18
mutant "the picture lags behind the pointer" src/modules/Overview/OverviewGrid.qml "Qt.point(p.x - _grab.x, p.y - _grab.y)" "Qt.point(p.x - _grab.x - 12, p.y - _grab.y)"
mutant "Escape closes the view in the middle of a drag" src/bar/panels/OverviewPanel.qml "event.key === Qt.Key_Escape && grid.dragging" "false"
mutant "dropped beside the workspaces it still goes" src/modules/Overview/OverviewGrid.qml "grid.letGo(grid.dropIndex)" "grid.letGo(Math.max(1, grid.dropIndex))"
mutant "the view follows the window" src/services/compositor/NiriBackend.qml "focus: false" "focus: true"
mutant "it waits for ever for a window niri will not move" src/modules/Overview/OverviewGrid.qml "if (sent) landing.restart(); else fly.restart()" "if (!sent) fly.restart()"
bar_end
