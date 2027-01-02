#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-look-default-test.sh: Drift is the look, on a new home and on one that
#  had another (SettingsService.qml, lookVersion), for the bar and for the login and
#  lock screens.
#
#  Before Drift every save wrote both styles, chosen or not. So a settings.json
#  without lookVersion is moved to Drift once, keeping everything else; what is
#  chosen after that stands, over logins and over "Reset look and layout".
#  Each run is one login of the real service on a private headless compositor.
#  Skips cleanly (status 0) without quickshell or a compositor.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=tests/lib/headless.sh
. "$here/lib/headless.sh"
headless_require quickshell python3
headless_begin
staged="$root/.look-default-test.qml"
cleanup() { rm -f "$staged"; headless_cleanup; }
trap cleanup EXIT INT TERM
headless_start labwc 1280x800 || exit 0
cp "$here/look-default-test.qml" "$staged"

file="$HOME/.config/rime-shell/src/user_data/settings.json"
mkdir -p "$(dirname "$file")"
pass=0; fail=0
is() { if [ "$2" = "$3" ]; then echo "  PASS  $1"; pass=$((pass + 1)); else echo "  FAIL  $1 [wanted $3, got $2]"; fail=$((fail + 1)); fi; }
login() {   # login [CHOICE]: "first-look look radius lock"
    LOOK_DO="${1:-}" timeout 40 quickshell -p "$staged" 2>&1 | sed -n 's/.*RESULT //p' | tail -1
}
kept() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("barStyle"), d.get("lookVersion"), d.get("cornerRadius"), d.get("lockStyle"))' "$file" 2>&1; }

rm -f "$file"
is "a new home starts in Drift" "$(login)" "drift drift 17 drift"
is "and its file says so" "$(kept)" "drift 1 17 drift"

for old in classic floe thaw; do
    printf '{"barStyle":"%s","lockStyle":"classic","cornerRadius":23}' "$old" > "$file"
    is "a home that had $old starts in Drift, from the first frame, its other settings kept" "$(login)" "drift drift 23 drift"
    is "and that is written down" "$(kept)" "drift 1 23 drift"
done
printf '{"cornerRadius":23}' > "$file"
is "a file from before there was a choice" "$(login)" "drift drift 23 drift"

for new in classic floe thaw drift; do
    login "$new" > /dev/null
    is "$new chosen after the move is kept" "$(kept)" "$new 1 23 drift"
    is "and is there at the next login, from the first frame" "$(login)" "$new $new 23 drift"
done

login classic > /dev/null; login reset > /dev/null
is "a reset goes to Drift" "$(kept)" "drift 1 17 drift"
login classic > /dev/null
is "and Classic can be chosen after it" "$(login)" "classic classic 17 drift"

login lock:classic > /dev/null
is "Classic login and lock screens chosen after the move are kept" "$(kept)" "classic 1 17 classic"
is "and are there at the next login" "$(login)" "classic classic 17 classic"

printf '{"barStyle":"nonsense","lookVersion":1}' > "$file"
is "a look that does not exist is Drift" "$(login)" "drift drift 17 drift"
printf '{"barStyle":"clas' > "$file"
is "a file that cannot be read is Drift" "$(login)" "drift drift 17 drift"

# The background: pure black whatever colours the wallpaper gave, unless one is
# set in Settings. A light palette keeps its own, its text is dark; so does the
# phone.
colors="$HOME/.cache/rime-shell/colors.json"; mkdir -p "$(dirname "$colors")"
background() { env "$@" timeout 40 quickshell -p "$staged" 2>&1 | sed -n 's/.*BACKGROUND //p' | tail -1; }
palette() { printf '{"background":"%s","active":"#fab898","text":"%s","subtext":"#c0b0a8","border":"#50443c","iconFont":"#d8c2b8"}' "$1" "$2" > "$colors"; }
rm -f "$colors"
is "no palette yet: black" "$(background A=1)" "#000000"
is "no palette yet on the phone: its own" "$(background RIME_PHONE=1)" "#1a282a"
palette "#171210" "#ece0dc"
is "a wallpaper's dark palette: black" "$(background A=1)" "#000000"
is "the phone keeps the palette's own" "$(background RIME_PHONE=1)" "#171210"
palette "#fff8f5" "#201a17"
is "a light palette keeps its own" "$(background A=1)" "#fff8f5"

echo "RESULT: look-default: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
