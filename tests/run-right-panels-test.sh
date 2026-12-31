#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-right-panels-test.sh: notifications, battery and sound in the new top bar
#  (tests/right-panels-test.qml), on a private headless labwc with a private
#  UPower (tests/lib/fake-power.py), rimed (tests/lib/fake-rimed.py) and, where
#  it is installed, a real PipeWire with pretend devices.
#
#  Notifications come in over D-Bus as an app sends them, and what the app hears
#  back is read off the bus. Not covered: a real battery and real sound cards.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
# shellcheck source=tests/lib/fake-system-bus.sh
. "$bar_here/lib/fake-system-bus.sh"
for n in wtype gdbus busctl; do command -v "$n" >/dev/null || { echo "SKIP: $n is not installed"; exit 0; }; done
BAR_WTYPE="$(command -v wtype)"; busctl="$(command -v busctl)"; export BAR_WTYPE
bar_begin right-panels
ln -sf "$busctl" "$HEADLESS_W/bin/busctl"
fake_bus_start "$HEADLESS_W/sysbus" || exit 1
fake_rimed_start || exit 1
python3 "$bar_here/lib/fake-power.py" & power=$!
export RP_CALLS="$FAKE_RIMED_LOG" RP_HEARD="$HEADLESS_W/heard" RP_SOUND=0
pids=("$power")
if command -v pipewire wireplumber pw-cli pw-play >/dev/null; then
    export PIPEWIRE_RUNTIME_DIR="$XDG_RUNTIME_DIR"
    pipewire > "$HEADLESS_W/pw.log" 2>&1 & pids+=($!); sleep 1
    wireplumber > "$HEADLESS_W/wp.log" 2>&1 & pids+=($!); sleep 2
    dev() { pw-cli create-node adapter "{ factory.name=support.null-audio-sink node.name=$1 node.description=\"$2\" media.class=$3 object.linger=true audio.position=[FL FR] monitor.channel-volumes=true }" >> "$HEADLESS_W/pw.log" 2>&1; }
    dev phones Headphones Audio/Sink; dev speakers Speakers Audio/Sink; dev hdmi "HDMI monitor" Audio/Sink; dev mic Microphone Audio/Source
    python3 - "$HEADLESS_W/silence.wav" <<'PY'
import sys, wave
w = wave.open(sys.argv[1], "wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(8000); w.writeframes(bytes(4 * 8000 * 900)); w.close()
PY
    for a in Film Music; do pw-play -P "{ application.name=$a media.name=\"$a piece\" }" "$HEADLESS_W/silence.wav" >> "$HEADLESS_W/pw.log" 2>&1 & pids+=($!); done
    RP_SOUND=1
elif [ "${RP_NEED_SOUND:-0}" = 1 ]; then echo "RESULT: right-panels: PipeWire is not installed"; exit 1
fi
end() { kill "${pids[@]}" 2>/dev/null; kill "${ear:-0}" 2>/dev/null; fake_bus_stop; bar_cleanup; }
trap end EXIT INT TERM
bar_stage() {
    [ -z "${ear:-}" ] || kill "$ear" 2>/dev/null
    # What an earlier run left would answer for this one.
    : > "$RP_HEARD"; : > "$RP_CALLS"
    dbus-monitor --session "interface='org.freedesktop.Notifications',type='signal'" 2>/dev/null | sed -u "s/string \"\(.*\)\"/'\1'/" >> "$RP_HEARD" & ear=$!
}
bar_shipped $((RP_SOUND ? 28 : 20))
mutant "Escape closes the panel with the answer" src/bar/panels/NotificationCard.qml "Keys.onEscapePressed: { root.owner.replyId = null; root.focusIt() }" ""
mutant "an empty answer is sent" src/bar/panels/NotificationCard.qml 'text.trim() === "" ||' ""
mutant "the cards leave all at once" src/bar/panels/NotificationCard.qml "order.length - 1 - i" "0"
mutant "the charge limit is only shown" src/services/system/ChargeLimit.qml "        write.running = true
" ""
[ "$RP_SOUND" = 0 ] || mutant "every app has the same volume" src/bar/panels/AppsPage.qml "app.audio.volume = v;" "Pipewire.defaultAudioSink.audio.volume = v;"
bar_end
