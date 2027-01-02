#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-update-run-test.sh: an update started from the shell
#  (tests/update-run-test.qml), with the top bar and Settings on a private
#  headless labwc.
#
#  It runs in the background, with no terminal: Settings steps aside while the
#  password is asked for and comes back to show it, the plate beside the clock
#  says how far the download is, and a click there opens Settings on it. busctl
#  is a stand-in that answers what the test says, and the updater's progress
#  file is written by the test, as rime-os writes it. Then each of these is
#  broken.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"

bar_stage() {
    local W="$HEADLESS_W"
    export UP_RECORD="$W/ran" UP_ANSWER="$W/answer" UP_SHOTS="${UPDATE_RUN_SHOTS:-}" \
        RIME_UPDATE_STATE="$W/update-state" RIME_LIVE_STATUS="$W/live/status.json" RIME_UPDATE_PROGRESS="$W/live/progress.json" \
        RIME_UPDATE_REARM_MS=300 RIME_UPDATE_BEAT_MS=400 RIME_RELEASE_JSON="$W/none.json" RIME_RELEASE_DELAY_MS=600000
    rm -rf "$W/live" "$UP_ANSWER"; : > "$UP_RECORD"
    printf 'state=available\ndigest=sha256:abc\nrelease=2027.01.02\nrunning=2027.01.01\n' > "$RIME_UPDATE_STATE"
    printf '#!/bin/sh\necho "terminal $*" >> "%s"\n' "$UP_RECORD" > "$W/bin/xdg-terminal-exec"
    # The answer: seconds to wait, the exit status, and what it says.
    cat > "$W/bin/busctl" <<'X'
#!/bin/sh
case "$*" in *Updates*Apply*) ;; *) exit 1 ;; esac
echo "busctl $*" >> "$UP_RECORD"
read -r wait code text < "$UP_ANSWER"
sleep "$wait"; [ -z "$text" ] || echo "$text" >&2; exit "$code"
X
    chmod +x "$W/bin/xdg-terminal-exec" "$W/bin/busctl"
}
bar_begin update-run
bar_shipped 31
mutant "the password window opens under Settings" src/nexus/Nexus.qml "NexusState.open && !NexusState.aside" "NexusState.open"
mutant "Settings stays away" src/services/UpdateRunService.qml "        NexusState.aside = false" ""
mutant "a click on the plate does nothing" src/bar/BarDoing.qml 'root.what === "update") { Popups.closeAll(); NexusState.openAt("updates", root.screenName) }' 'root.what === "update") {}'
mutant "every percent makes the plate fade" src/bar/BarDoing.qml '(root.bold || root.what === "update" && root._shape(root._text(id)) === root._shape(root.text))' 'root.bold'
mutant "the updater's silence is not noticed" src/services/UpdateRunService.qml "++root._quiet >= root.patience" "false"
mutant "the last run's file is taken for this one's" src/services/UpdateRunService.qml "if (root._told || p.ok && p.state" "if (p.ok || p.ok && p.state"
mutant "a closed password window opens Settings" src/services/UpdateRunService.qml 'if (r.kind === "declined") return ' 'if (r.kind === "declined") {} '
bar_end
