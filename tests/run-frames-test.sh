#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-frames-test.sh: Rime.Frames (src/native/rime-frames-plugin.cpp) keeps a
#  window under a finger from being drawn a refresh late.
#
#  A real quickshell on a headless labwc, a moving finger, and Qt's own log
#  beside the Wayland one: how long after a frame was begun, with the finger read,
#  was it handed over? Qt's threaded loop holds it until the next refresh; with
#  the plugin it goes as soon as it is drawn. Every frame must still come, and
#  each with a newer place of the finger.
#
#  RIME_FRAMES_IMPORTS names a directory with Rime/Frames in it, built already.
#  Without it this builds one, for which it needs moc, pkg-config and Qt.
#  RIME_TOUCH_SHIM: as for run-mobile-shell-test.sh.
# ─────────────────────────────────────────────────────────────────────────────
set -u
here="$(cd "$(dirname "$0")" && pwd)"; root="$(dirname "$here")"
. "$here/lib/headless.sh"
headless_require quickshell labwc python3
[ -n "${RIME_TOUCH_SHIM:-}" ] || { echo "SKIP: RIME_TOUCH_SHIM is not set"; exit 0; }
headless_begin
cleanup() { headless_cleanup; }
trap cleanup EXIT INT TERM
W="$HEADLESS_W"
imports="${RIME_FRAMES_IMPORTS:-}"
if [ -z "$imports" ]; then
    moc="${MOC:-$(pkg-config --variable=libexecdir Qt6Core 2>/dev/null)/moc}"
    [ -x "$moc" ] || { echo "SKIP: no moc to build the plugin with (MOC=)"; exit 0; }
    imports="$W/imports"; "$root/src/native/build-frames.sh" "$imports" "$moc" || { echo "FAIL: the plugin did not build"; exit 1; }
fi
mkfifo "$W/touch"
real="$(command -v labwc)"
printf '#!/bin/sh\nexport LD_PRELOAD="%s"\nexec "%s" "$@"\n' "$RIME_TOUCH_SHIM" "$real" > "$W/bin/labwc"; chmod +x "$W/bin/labwc"
export RIME_TOUCH_FIFO="$W/touch" QT_QPA_PLATFORM=wayland
headless_start labwc 400x900 || exit 0
unset QT_QUICK_BACKEND QSG_RENDER_LOOP

for w in plain paced; do
    mkdir "$W/$w"
    cat > "$W/$w/shell.qml" <<QML
import QtQuick
import Quickshell
import Quickshell.Wayland
$([ "$w" = paced ] && echo "import Rime.Frames")
ShellRoot {
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        WlrLayershell.layer: WlrLayer.Overlay
        color: "black"
        Rectangle { id: r; width: 100; height: 100; color: "white" }
        MouseArea { anchors.fill: parent; onPositionChanged: m => { r.y = m.y; console.log("FINGER " + m.y) } }
    }
}
QML
done
python3 - "$W" "$imports" <<'PY'
import os, re, statistics, subprocess, sys, threading, time
W, imports = sys.argv[1:]
passed = failed = 0


def chk(ok, what):
    global passed, failed
    passed, failed = passed + ok, failed + (not ok)
    print(("  PASS  " if ok else "  FAIL  ") + what)


def run(which):
    env = dict(os.environ, WAYLAND_DEBUG="client", QML_IMPORT_PATH=imports, QML2_IMPORT_PATH=imports,
               QT_LOGGING_RULES="qt.scenegraph.time.renderloop.debug=true")
    p = subprocess.Popen(["quickshell", "-p", "%s/%s" % (W, which)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
    lines = []

    def read():
        rest = b""
        while True:
            data = os.read(p.stdout.fileno(), 1 << 16)
            now = time.monotonic()
            if not data:
                return
            *whole, rest = (rest + data).split(b"\n")
            lines.extend((now, x.decode("utf-8", "replace")) for x in whole)
    threading.Thread(target=read, daemon=True).start()
    until = time.monotonic() + 20
    while not any("Configuration Loaded" in x for _, x in lines) and time.monotonic() < until:
        time.sleep(0.1)
    time.sleep(1)
    first = len(lines)
    with open(W + "/touch", "w", buffering=1) as finger:
        finger.write("down 1 0.5 0.2\n")
        t0 = time.monotonic()
        for i in range(300):
            time.sleep(max(0, t0 + i / 113 - time.monotonic()))
            finger.write("move 1 0.5 %.6f\n" % (0.2 + 0.6 * i / 300))
        finger.write("up 1\n")
    time.sleep(0.5)
    p.kill(); p.wait()
    begun, held, fresh, seen, attached = [], [], 0, None, False
    y, frames = None, 0
    for t, x in lines[first:]:
        m = re.search(r"FINGER ([\d.]+)", x)
        if m:
            y = m.group(1)
        elif "polishAndSync: start" in x:
            begun.append(t); frames += 1
            fresh += y != seen; seen = y
        elif re.search(r"-> wl_surface.*\.attach", x):
            attached = True
        elif re.search(r"-> wl_surface.*\.commit", x) and attached:
            attached = False
            if begun:
                held.append((t - begun.pop(0)) * 1000)
    text = "\n".join(x for _, x in lines)
    if len(held) < 60:
        print(text[-3000:])
        return None
    return dict(held=statistics.median(held), frames=len(held), fresh=fresh / frames, text=text)


plain, paced = run("plain"), run("paced")
if not plain or not paced:
    chk(False, "a finger moves something on the screen")
else:
    print("  note: held for %.1f ms, %.1f with the plugin; %d and %d frames, %.0f and %.0f %% with the finger moved on"
          % (plain["held"], paced["held"], plain["frames"], paced["frames"], 100 * plain["fresh"], 100 * paced["fresh"]))
    chk("Cannot filter events" not in paced["text"] and "not installed" not in paced["text"], "the plugin loads, on the application's own thread")
    chk(paced["held"] < plain["held"] - 5, "a frame is handed over as soon as it is drawn, not a refresh later")
    chk(paced["frames"] > 0.9 * plain["frames"], "as many of them as before")
    chk(paced["frames"] < 1.15 * plain["frames"], "and none drawn twice")
    chk(paced["fresh"] > 0.93, "each with the finger where it is now")
print("run-frames-test: passed=%d failed=%d" % (passed, failed))
sys.exit(failed > 0)
PY
