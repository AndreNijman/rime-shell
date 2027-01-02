#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# run-release-service-test.sh — after an update, the Shell shows what that
# release changed once, in its own window (src/services/ReleaseService.qml + release.js).
#
#     ./tests/run-release-service-test.sh
#
# The REAL service, in the private headless compositor (tests/lib/headless.sh),
# with everything it reaches outside itself replaced by a recorder on PATH:
#   the notes   (RIME_RELEASE_NOTES) hold the release, or not ($STUB_NOTES)
#   rpm-ostree  says whether a deployment to roll back to exists ($STUB_ROLLBACK)
#   notify-send records its arguments and "clicks" $STUB_ACTION
#   the opener  (RIME_RELEASE_OPENER) records what the browser would get: nothing
# and one state file carried from run to run, as a user's is across boots.
# release-test.js covers every decision; this covers that the service reads
# the image's file, waits for the notes, opens the window without the keyboard,
# remembers, never opens twice, and falls back to a notification.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$root/tests/lib/headless.sh"
headless_require quickshell
headless_begin
staged="$root/.release-service-test.qml"
cleanup() { rm -f "$staged"; headless_cleanup; }
trap cleanup EXIT INT TERM
headless_start labwc 1280x800 || exit 0
cp "$here/release-service-test.qml" "$staged"

W="$HEADLESS_W/rel"; mkdir -p "$W"
B="$HEADLESS_W/bin"   # headless.sh put this first on PATH
# Its stubs are SYMLINKS to one shared _stub: writing over one would rewrite
# every stubbed command. Remove before writing.
rm -f "$B/rpm-ostree" "$B/notify-send"
cat > "$B/rpm-ostree" <<'EOF'
#!/bin/sh
if [ "${STUB_ROLLBACK:-0}" = 1 ]; then
  echo '{"deployments":[{"booted":true,"staged":false},{"booted":false,"staged":false}]}'
else
  echo '{"deployments":[{"booted":true,"staged":false},{"booted":false,"staged":true}]}'
fi
EOF
cat > "$B/notify-send" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$W/notify.log"
printf '%s\n' "\${STUB_ACTION:-}"
EOF
cat > "$W/opener" <<EOF
#!/bin/sh
printf '%s\n' "\$1" >> "$W/opened.log"
EOF
chmod +x "$B/rpm-ostree" "$B/notify-send" "$W/opener"

state="$HOME/.local/state/rime/releases.json"
settings="$HOME/.config/rime-shell/src/user_data/settings.json"
release() { printf '{"schema":1,"id":"%s","version":"%s","notes":"https://rimeos.com/updates/%s"}\n' "$1" "$1" "$1" > "$W/release.json"; }

pass=0; fail=0
ok()  { echo "  ok   $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL $1"; fail=$((fail + 1)); }
opened() { [ "$WINDOW" = - ] || echo "$WINDOW"; }
browser() { cat "$W/opened.log" 2>/dev/null; }
notified() { cat "$W/notify.log" 2>/dev/null; }

run() {   # run — one login: start the service, wait for its answer
    : > "$W/opened.log"; : > "$W/notify.log"
    local id; id="$(sed -n 's/.*"id":"\([^"]*\)".*/\1/p' "$W/release.json")"
    if [ "${STUB_NOTES:-1}" = 1 ]; then printf '{"schema":1,"releases":[{"id":"%s","title":"T","changes":[{"title":"A change"}]}]}' "$id" > "$W/notes.json"
    else rm -f "$W/notes.json"; fi
    timeout 40 env RIME_RELEASE_JSON="$W/release.json" RIME_RELEASE_OPENER="$W/opener" RIME_RELEASE_DELAY_MS=100 \
        RIME_RELEASE_NOTES="$W/notes.json" quickshell -p "$staged" > "$W/log" 2>&1
    RESULT="$(sed -n 's/.*RESULT //p' "$W/log" | tail -1)"; WINDOW="$(sed -n 's/.*WINDOW //p' "$W/log" | tail -1)"
    [ -z "$(browser)" ] || bad "the browser was opened: $(browser)"
}
st() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get(sys.argv[2], ""))' "$state" "$1" 2>/dev/null; }

echo "── a first install ──"
release 2026.09.29; rm -f "$state"; STUB_ROLLBACK=0 run
case "$RESULT" in record*) ok "no state and no deployment to roll back to: recorded ($RESULT)";; *) bad "first install: $RESULT";; esac
[ -z "$(opened)" ] && ok "…and nothing was opened" || bad "a first install opened $(opened)"
[ "$(st lastOpenedNotes)" = 2026.09.29 ] && ok "…and it is remembered as seen" || bad "state after first install: $(cat "$state" 2>/dev/null)"

echo "── the first update to an image that has release.json ──"
rm -f "$state"; STUB_ROLLBACK=1 STUB_NOTES=0 run
case "$RESULT" in pending*) ok "its notes are not here yet: held pending";; *) bad "no notes: $RESULT";; esac
[ -z "$(opened)" ] && ok "…and no window without them" || bad "opened with no notes: $(opened)"
[ "$(st pending)" = 2026.09.29 ] && ok "…and the pending release is saved" || bad "state: $(cat "$state" 2>/dev/null)"
STUB_ROLLBACK=1 run
[ "$(opened)" = "https://rimeos.com/updates/2026.09.29 quiet" ] && ok "the next start, the notes are here: the window, without the keyboard" \
    || bad "after the notes appeared: opened '$(opened)', result $RESULT"
[ "$(st lastOpenedNotes)" = 2026.09.29 ] && [ -z "$(st pending)" ] && ok "…marked seen, nothing pending" || bad "state: $(cat "$state")"
STUB_ROLLBACK=1 run
[ -z "$(opened)" ] && ok "the next start of the same release opens nothing" || bad "opened again: $(opened)"

echo "── a forward update ──"
release 2026.09.30; STUB_ROLLBACK=1 run
[ "$(opened)" = "https://rimeos.com/updates/2026.09.30?from=2026.09.29 quiet" ] && ok "the new release, since the one before it" \
    || bad "forward update opened '$(opened)'"

echo "── a rollback ──"
release 2026.09.29; STUB_ROLLBACK=1 run
case "$RESULT" in rollback*) ok "booting the older release is a rollback";; *) bad "rollback: $RESULT";; esac
[ -z "$(opened)" ] && ok "…no window" || bad "a rollback opened $(opened)"
grep -q "Rime rolled back" <<<"$(notified)" && ok "…a small notice instead" || bad "rollback notice: $(notified)"

echo "── notes turned off ──"
mkdir -p "$(dirname "$settings")"; printf '{"openReleaseNotes": false}' > "$settings"
release 2026.10.01; STUB_ROLLBACK=1 STUB_ACTION="" run
case "$RESULT" in notify*) ok "with the setting off: a notification, not the window";; *) bad "setting off: $RESULT";; esac
[ -z "$(opened)" ] && ok "…nothing opened unasked" || bad "opened with the setting off: $(opened)"
grep -q "See what changed" <<<"$(notified)" && ok "…the notification offers the notes" || bad "notification: $(notified)"
release 2026.10.02; STUB_ROLLBACK=1 STUB_ACTION=open run
[ "$(opened)" = "https://rimeos.com/updates/2026.10.02?from=2026.10.01" ] && grep -q "See what changed" <<<"$(notified)" \
    && ok "…and choosing \"See what changed\" opens it" \
    || bad "the notification's action opened '$(opened)' (notified: $(notified))"
rm -f "$settings"

echo "── a dev image ──"
printf '{"schema":1,"id":"dev","version":"dev","notes":""}\n' > "$W/release.json"; STUB_ROLLBACK=1 run
[ -z "$(opened)" ] && [ -z "$(notified)" ] && ok "a dev image (no notes URL) does nothing" || bad "dev image: $(opened) $(notified)"

echo
echo "release-service: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
