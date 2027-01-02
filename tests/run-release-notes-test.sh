#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-release-notes-test.sh — "What's in this update", in its own window
#  (windows/ReleaseNotes.qml, services/ReleaseNotesService.qml).
#
#  The whole shell under a headless labwc, keys from wtype, the pointer from
#  tests/lib/vpointer.py. rimeos.com is a folder behind a stand-in curl, which
#  writes down every address it is asked for and fails while there is "no
#  network". What is asserted:
#
#    * with the notes the update brought, the window opens with no network at
#      all, full, and nothing is ever fetched;
#    * notes the update did not bring are fetched in the background as soon as
#      the checker names the release, before anybody asks, kept on disk, and
#      are there on the next start with no network;
#    * with neither, the window says so, and fills in by itself once the
#      network is back;
#    * Escape and a click on the close button close it; opened from Settings,
#      Settings makes room and comes back;
#    * a press beside it gives the keyboard away and leaves it open.
#
#  SHOTS=<dir> keeps pictures of it.
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wtype python3

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

headless_begin
qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM
[ -e /dev/dri/renderD128 ] && export HEADLESS_WLR_RENDERER=gles2
headless_start labwc 1920x1080 || exit 0

W="$HEADLESS_W/notes"; mkdir -p "$W/site/updates"
ud="$HOME/.config/rime-shell/src/user_data"; mkdir -p "$ud"
printf '{"lookVersion":1,"reduceMotion":%s}' "${REDUCE_MOTION:-false}" > "$ud/settings.json"
headless_rime_palette dark
log="$W/shell.log"; asked="$W/asked"; : > "$asked"
fixture="$here/fixtures/release-notes.json"
cache="$HOME/.cache/rime-shell/release-notes.json"
[ -n "${XDG_CACHE_HOME:-}" ] && cache="$XDG_CACHE_HOME/rime-shell/release-notes.json"

# The site: index.json and a file per release, from the fixture.
python3 - "$fixture" "$W/site/updates" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
json.dump({"schema": 1, "releases": [{"id": r["id"], "maintenance": r["maintenance"]} for r in d["releases"]]}, open(sys.argv[2] + "/index.json", "w"))
for r in d["releases"]: json.dump(r, open(sys.argv[2] + "/" + r["id"] + ".json", "w"))
PY
rm -f "$HEADLESS_W/bin/curl"
cat > "$HEADLESS_W/bin/curl" <<EOF
#!/bin/sh
[ -e "$W/online" ] || { echo offline >> "$asked"; exit 6; }
for a; do case "\$a" in
  https://rimeos.com/*) echo "\$a" >> "$asked"; cat "$W/site/\${a#https://rimeos.com/}" 2>/dev/null; printf '\\036' ;;
esac; done
EOF
chmod +x "$HEADLESS_W/bin/curl"
newest="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["releases"][0]["id"])' "$fixture")"
before="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["releases"][4]["id"])' "$fixture")"
page="https://rimeos.com/updates/$newest?from=$before"

start_shell() {   # start_shell <the OS's notes file>
    : > "$log"
    RIME_RELEASE_NOTES="$1" RIME_RELEASE_NOTES_FETCH=1 RIME_UPDATE_STATE="$W/run/state" RIME_LIVE_STATUS="$W/none/status.json" \
        RIME_UPDATE_REARM_MS=300 quickshell -p "$root/shell.qml" > "$log" 2>&1 &
    qs=$!
    local _
    for _ in $(seq 1 120); do grep -q "Configuration Loaded" "$log" && break; sleep 0.25; done
    grep -q "Configuration Loaded" "$log" || { echo "RESULT: the shell did not load"; tail -20 "$log"; exit 1; }
    sleep 2
}
stop_shell() { kill "$qs" 2>/dev/null; wait "$qs" 2>/dev/null; qs=""; }
ipc()   { quickshell -p "$root/shell.qml" ipc call "$@" 2>/dev/null; }
notes() { ipc release-notes "$@"; }
until_() { local n=$(( $1 * 5 )) _; shift; for _ in $(seq 1 "$n"); do "$@" && return 0; sleep 0.2; done; return 1; }
# shellcheck disable=SC2254   # a pattern on purpose
is()    { case "$(notes state)" in $1) return 0;; esac; return 1; }
SHOTS_DIR="${SHOTS:-}"
shot()  { [ -n "$SHOTS_DIR" ] && command -v grim >/dev/null && mkdir -p "$SHOTS_DIR" && grim "$SHOTS_DIR/$1.png"; return 0; }

echo "── the notes came with the update, and there is no network ──"
start_shell "$fixture"
wtype -k Shift_L; sleep 0.3          # the first wtype key of a session is lost
notes open "$page" >/dev/null
is "open $newest rows=[1-9]*" && ok "it opens, full ($(notes state))" || bad "opened offline: $(notes state)"
sleep 1; shot notes
wtype -k End; sleep 0.5; shot notes-end
wtype -k Escape
until_ 3 is closed && ok "Escape closes it" || bad "after Escape: $(notes state)"
[ ! -s "$asked" ] && ok "nothing was fetched" || bad "fetched: $(cat "$asked")"
[ "$(notes open https://evil.example/updates)" != "release notes open" ] && is closed \
    && ok "another site's address is refused" || bad "opened https://evil.example"

ipc nexus open updates >/dev/null; sleep 1
notes open "$page" >/dev/null; sleep 0.8
[ "$(ipc nexus toggle updates)" = "nexus open at updates" ] && ok "opened from Settings, Settings makes room" || bad "Settings was still open under it"
ipc nexus close >/dev/null; notes close >/dev/null; sleep 0.5
ipc nexus open updates >/dev/null; sleep 0.8; notes open "$page" >/dev/null; sleep 0.8
wtype -k Escape; sleep 1
is closed && [ "$(ipc nexus toggle updates)" = "nexus closed" ] && ok "…and is back on its Updates page after" || bad "Settings did not come back"

if command -v python3 >/dev/null && [ -f "$here/lib/vpointer.py" ]; then
    notes open "$page" >/dev/null; sleep 1
    python3 "$here/lib/vpointer.py" 1920 1080 click 60 900 >/dev/null 2>&1; sleep 0.5
    is "open *" && ok "a press beside it leaves it open" || bad "a press beside it: $(notes state)"
    # The card is 760 x 680 in the middle; its close button ends 20 in from the corner.
    python3 "$here/lib/vpointer.py" 1920 1080 click 1303 237 >/dev/null 2>&1
    until_ 3 is closed && ok "its close button closes it" || bad "the close button: $(notes state)"
fi
stop_shell

echo "── the update brought none: fetched before anybody asks ──"
touch "$W/online"
start_shell /nonexistent
[ ! -s "$asked" ] && ok "no update, nothing fetched" || bad "fetched with no update: $(cat "$asked")"
mkdir -p "$W/run"; printf 'state=available\ndigest=sha256:%064d\nrelease=%s\nrunning=%s\n' 4 "$newest" "$before" > "$W/run/state"
until_ 10 test -s "$cache" && ok "an update is found: its notes are fetched and kept" || bad "nothing at $cache (asked: $(cat "$asked"))"
want="https://rimeos.com/updates/index.json $(python3 -c 'import json,sys; print(" ".join("https://rimeos.com/updates/%s.json" % r["id"] for r in json.load(open(sys.argv[1]))["releases"][:4]))' "$fixture")"
[ "$(tr '\n' ' ' < "$asked")" = "$want " ] && ok "the list, then only the releases in between, once" || bad "asked for: $(cat "$asked")"
stop_shell

rm -f "$W/online"; : > "$asked"
start_shell /nonexistent
notes open "" >/dev/null
is "open $newest rows=[1-9]*" && ok "after a restart with no network they are still here" || bad "from the cache: $(notes state)"
[ ! -s "$asked" ] && ok "and nothing was fetched again" || bad "fetched: $(cat "$asked")"
stop_shell

echo "── nothing here, and no network ──"
rm -f "$cache"
start_shell /nonexistent
notes open "" >/dev/null; sleep 1; shot notes-waiting
is "waiting $newest rows=0" && ok "it says the notes are not here yet" || bad "without notes: $(notes state)"
touch "$W/online"
until_ 15 is "open $newest rows=[1-9]*" && ok "the network is back: they appear by themselves" || bad "still $(notes state) (asked: $(tail -3 "$asked"))"
stop_shell

if grep -E "WARN|ERROR" "$log" | grep -E "ReleaseNotes|releasenotes|ReleaseService" >/dev/null; then
    bad "the log has nothing from these files"; grep -E "WARN|ERROR" "$log" | grep -E "ReleaseNotes|releasenotes|ReleaseService" | sort -u | head -5
else ok "the log has nothing from these files"; fi

echo
echo "release-notes: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
