#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-store-app-test.sh: Rime Apps (app-store.qml), driven by a finger.
#
#  On the rig of tests/lib/phone-app.sh, with tests/store-helper-fake.py in the
#  place of rime-apps-helper. It asserts what a finger on a screen asked the
#  helper for, and that what the helper says gets on the screen.
#
#    * the shelves, the kinds, and an app's page: what it costs, what it reaches
#    * getting, stopping, a failure in words, opening, removing (which asks)
#    * search from the bottom, best match nearest the thumb
#    * updates, one and all; the first list, on mobile data and without any
#    * Android: setting it up, its apps among the others, repositories on, off,
#      added and removed
#    * an app file: what it is, installed on a tap and not before, and why not
#    * in the phone's own shell: its icon, its keyboard, the swipe back, and
#      nothing drawn while nothing changes
#
#  `alone` or `phone` runs the first part or the last by itself.
#  SHOTS=<dir> keeps a picture of every screen. RIME_TOUCH_SHIM as in
#  run-mobile-shell-test.sh.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 wtype node
app=rime-apps target=store suite=run-store-app-test
# shellcheck source=tests/lib/phone-app.sh
. "$here/lib/phone-app.sh"
phone_app_begin

headless_rime_palette ${PALETTE:-dark}
export LC_ALL=C.UTF-8 RIME_SHELL_DIR="$root"
export FAKE_STORE_LOG="$W/asked" FAKE_STORE_SAY="$W/say"
# A week in which Foliate is on the cover.
export RIME_APPS_NOW=1209600
export RIME_APPS_HELPER="${RIME_APPS_HELPER:-$here/store-helper-fake.py}"
: > "$W/asked"
# What an app that was got starts: it says so, and ends.
export XDG_DATA_DIRS="$W/share"
mkdir -p "$W/share/applications"
launcher() { printf '[Desktop Entry]\nType=Application\nName=%s\nExec=sh -c "echo %s >> %s"\n' "$2" "$1" "$W/opened" > "$W/share/applications/$1.desktop"; }
launcher org.gnome.Fractal Fractal; launcher org.gnome.clocks Clocks; : > "$W/opened"
opened() { grep -qx "$1" "$W/opened"; }
card() { is "len([j for j in s['state']['jobs'] if j['id'] == '$1']) == $2"; }

phone_app_start

if [ "${1:-}" != phone ]; then
echo "── the first page ──"
FAKE_STORE_START=ask "$root/bin/rime-apps" > "$W/qs.log" 2>&1 & qs=$!
if until_ 20 is "s['pages'] == ['HomePage'] and s['state']['catalog'] == 'ask'"; then ok "on mobile data it asks before fetching the list"; else bad "it did not open (state: $(state))"; tail -20 "$W/qs.log"; exit 1; fi
until_ 5 grep -q "touchscreen added" "$W/comp.log" || { bad "the compositor has no touchscreen"; exit 1; }
sleep 0.4; shot first-ask
never "and does not fetch it by itself" "v['do'] == 'refresh'"
press "Get it now"; asked "a tap does" "v['do'] == 'refresh'"
want "and the apps are there" "s['state']['catalog'] == 'ready'"; until_ 4 place "Podcasts" >/dev/null; shot home

under() { read -r _ y <<<"$(place "$1")"; [ "${y:-0}" -gt "$2" ]; }
until_ 4 under "Foliate" 250 && ok "one of them under its own picture" || bad "no cover"
fresh; swipe 216 600 216 400 900; sleep 0.8; press "Get Shortwave"; asked "a small one is got from the list" "v['do'] == 'install' and v['id'] == 'de.haeckerfelix.Shortwave'"
want "and there it stays" "'de.haeckerfelix.Shortwave' in s['state']['installed'] and not s['state']['jobs'] and s['pages'] == ['HomePage']"
swipe 216 200 216 600 150; sleep 0.8; fresh; press "Get LocalSend"; page "a big one opens its page first" AppInfoPage; never "and is not got" "v['do'] == 'install'"
until_ 4 place "Get, 182 MB" >/dev/null && ok "where it says how big" || bad "no size on the button"; press "Back"; page "back" HomePage

echo "── an app ──"
fresh; press "Podcasts"; page "tapped, it opens" AppInfoPage
asked "what it is gets asked for" "v['do'] == 'app' and v['id'] == 'org.gnome.Podcasts'"
asked "and what it costs" "v['do'] == 'cost' and v['id'] == 'org.gnome.Podcasts'"
until_ 4 place "Get, 182 MB" >/dev/null && ok "the button says how big the download is" || bad "no size on the button"; shot app
swipe 216 650 216 150 150; sleep 0.6; shot app-more
fresh; press "Get, 182 MB"; asked "it is asked for by name" "v['do'] == 'install' and v['id'] == 'org.gnome.Podcasts' and v['name'] == 'Podcasts' and v['kind'] == 'flathub'"
until_ 3 is "any(j['step'] == 'downloading' for j in s['state']['jobs'])"; shot app-getting
launcher org.gnome.Podcasts Podcasts
want "and then it is there" "'org.gnome.Podcasts' in s['state']['installed'] and not s['state']['jobs']"
until_ 4 place "Open" >/dev/null && ok "with a button to open it" || bad "no Open"; sleep 0.3; shot app-here
press "Open"; until_ 4 opened org.gnome.Podcasts && ok "which opens it, though it came after the store started" || bad "it did not open"
fresh; press "Remove"; never "removing asks first" "v['do'] == 'remove'"; shot app-remove
press "Keep it"; never "and can be left" "v['do'] == 'remove'"
press "Remove"; press "Remove, keep its data"; asked "or done, keeping its data" "v['do'] == 'remove' and not v.get('data')"
want "and it is gone" "'org.gnome.Podcasts' not in s['state']['installed']"
wtype -s 120 -M alt -k Left -m alt; page "Alt+Left, the side swipe, goes back" HomePage

echo "── search ──"
press "Search apps"; typed "slow"; until_ 4 place "Slow" >/dev/null; shot search
read -r _ y <<<"$(place "Slow")"; [ "${y:-0}" -gt 600 ] && ok "the best match is the nearest to the thumb" || bad "it is at ${y:-nowhere}"
press "Slow"; page "tapped, it opens" AppInfoPage
press "Get, 182 MB"; until_ 3 card org.example.Slow 1
fresh; press "Cancel"; asked "a download can be stopped" "v['do'] == 'cancel' and v['id'] == 'org.example.Slow'"
want "and nothing is left of it" "not s['state']['jobs'] and 'org.example.Slow' not in s['state']['installed']"
press "Back"; page "back" HomePage
until_ 4 place "Slow" >/dev/null && ok "the search is still there" || bad "the search is gone"
press "Clear"; press "Search apps"; typed "broken"; press "Broken"; press "Get, 182 MB"
want "what fails stays, and says why" "s['state']['jobs'] and s['state']['jobs'][0]['step'] == 'failed'"; sleep 0.2; shot app-failed
fresh; press "Try again"; asked "it can be tried again" "v['do'] == 'install' and v['id'] == 'org.example.Broken'"; want "and fails again" "s['state']['jobs'] and s['state']['jobs'][0]['step'] == 'failed'"
press "OK"; want "until it is read" "not s['state']['jobs']"; press "Back"
press "Clear"; press "Search apps"; typed "drafting"; press "Drafting Table"; sleep 0.4; shot app-wide
until_ 3 is "s['pages'][-1] == 'AppInfoPage'" && [ -z "$(place "Not enough room")" ] && ok "what does not fit in the space left cannot be got" || bad "it can be got"
press "Back"; press "Clear"; press "Search apps"; typed "clocks"; press "Clocks, On this phone"
until_ 4 place "Open" >/dev/null; [ -z "$(place "Remove")" ] && ok "one that came with Rime is opened, not got or removed" || bad "Clocks can be removed"
press "Open"; until_ 4 opened org.gnome.clocks && ok "and opens its own copy" || bad "it did not open"
press "Back"; press "Clear"

echo "── the kinds ──"
fresh; for _ in 1 2 3; do swipe 216 640 216 160 150; sleep 0.4; done; shot home-kinds
press "Games"; page "one opens" ListPage; asked "with its apps" "v['do'] == 'list' and v['category'] == 'Games'"; sleep 0.3; shot list; press "Back"

echo "── updates ──"
say_ '{"updates":[{"id":"org.gnome.Fractal","name":"Fractal","version":"13","icon":""},{"id":"","name":"Shared parts","version":"","icon":"","parts":2}],"android":{"there":"ready","installed":{"org.example.map":{"name":"Pocket Map","icon":""}},"updates":[{"id":"org.example.map","name":"Pocket Map","version":"3","icon":""}]}}'
press "Yours, 3 to update"; page "what is here, and what is old" YoursPage; sleep 0.3; shot yours
fresh; press "Update all"; asked "all of Flathub's in one go" "v['do'] == 'update' and v['id'] == '' and v['kind'] == 'flathub'"
asked "and Android's" "v['do'] == 'update' and v['id'] == 'org.example.map' and v['kind'] == 'android'"
until_ 3 is "any(j['step'] == 'downloading' for j in s['state']['jobs'])"; shot yours-updating
want "and they are" "not s['state']['updates'] and not s['state']['android']['updates'] and not s['state']['jobs']"
fresh; press "Look for updates"; asked "looking is a tap" "v['do'] == 'refresh'"
press "Fractal"; page "each has its page" AppInfoPage; press "Back"; page "back" YoursPage
fresh; press "Search apps"; until_ 4 is "s['typing']"; typed "slow"; asked "the search is here too" "v['do'] == 'search' and v['text'] == 'slow'"; until_ 4 place "Slow" >/dev/null && ok "with the same answers" || bad "no answers"
wtype -s 120 -M alt -k Left -m alt; until_ 4 place "Fractal" >/dev/null && ! is "s['typing']" && ok "and a swipe back ends it where it began" || bad "it did not end"
wtype -s 120 -M alt -k Left -m alt; page "a swipe back from there goes to Find" HomePage; press "Yours"; press "Find"; page "and so does its tab" HomePage

echo "── Android ──"
say_ '{"android":{"there":"setup"}}'
for _ in 1 2 3; do swipe 216 500 216 100 150; sleep 0.5; done
press "Android apps, Not set up yet"; page "it says it is not there" AndroidPage; sleep 0.3; shot android-setup
fresh; press "Set up Android"; asked "and sets it up" "v['do'] == 'android_setup'"
say_ '{"android":{"there":"ready"}}'; until_ 4 place "F-Droid, 5,129 apps" >/dev/null && ok "then F-Droid is on" || bad "no F-Droid"; sleep 0.2; shot android
fresh; press "IzzyOnDroid, More open-source apps, as their makers built them"; asked "another is a tap" "v['do'] == 'repo' and v['id'] == 'izzy' and v['on']"
until_ 4 place "IzzyOnDroid, 1,312 apps" >/dev/null && ok "and its apps are there" || bad "it is not on"
press "Add a repository"; page "one more has a page" AddRepoPage; sleep 0.5; press "Address or link"; until_ 4 is "s['typing']"; typed "apps.example.org"; fresh; press "Add"
asked "which asks for it" "v['do'] == 'repo_add' and v['address'] == 'apps.example.org'"; until_ 4 place "It needs the fingerprint of its key too. The page you have the address from should show it." >/dev/null && ok "and says what is missing" || bad "it does not say"; shot android-add
press "Fingerprint of its key"; until_ 4 is "s['typing']"; typed "ab12"; press "Add"; page "with it, it is added" AndroidPage; asked "both given" "v['do'] == 'repo_add' and v['fingerprint'] == 'ab12'"
sleep 0.5; shot android-repos; press "Example Repo, 12 apps"; page "it can be gone into" RepoPage; sleep 0.4; shot android-repo
fresh; press "Remove"; asked "and removed" "v['do'] == 'repo_remove' and v['id'] == 'mine'"; page "which closes its page" AndroidPage; press "Back"; page "back" HomePage
press "Tools"; page "a kind has Android's apps too" ListPage; sleep 0.4; for _ in 1 2; do swipe 216 640 216 160 150; sleep 0.4; done; shot list-android
press "Plain Notes, Android app"; page "each says so" AppInfoPage; sleep 0.4; shot android-app
until_ 4 place "The camera" >/dev/null && ok "what it can use is there before it is got" || bad "it does not say what it can use"
press "Get"; asked "and are got the same way" "v['do'] == 'install' and v['kind'] == 'android' and v['id'] == 'org.example.notes'"
want "and are there" "'org.example.notes' in s['state']['android']['installed']"
press "Back"; press "Back"; page "back" HomePage

echo "── an app file ──"
file() { : > "$W/$1"; fresh; "$root/bin/rime-apps" file "$W/$1"; page "$2" FilePage; asked "and is read" "v['do'] == 'open' and v['path'] == '$W/$1'"; }
file reader.apk "a file opens its own page"; until_ 4 place "Install" >/dev/null; sleep 0.4; shot file
place "Signed by Pocket Reader Makers, The same signature as in F-Droid" >/dev/null && ok "it says who signed it, and who else says so" || bad "no signer"
never "and nothing is installed by itself" "v['do'] == 'install'"
press "Install"; asked "a tap installs that file" "v['do'] == 'install' and v['kind'] == 'android' and v['id'] == 'org.example.reader' and v['file'] == 'opened-1'"
want "and it is there" "'org.example.reader' in s['state']['android']['installed']"; until_ 4 place "Open" >/dev/null && ok "ready to open" || bad "no Open"; sleep 0.3; shot file-done
fresh; press "Back"; asked "leaving lets go of the file" "v['do'] == 'close'"
file reader.apk "the same again"; until_ 4 place "Install again" >/dev/null && ok "is known to be" || bad "it does not say"
file other-signer.apk "one by somebody else"; until_ 4 place "Remove the one that is here" >/dev/null; sleep 0.4; shot file-clash
[ -z "$(place "Update")$(place "Install")" ] && ok "cannot go over it" || bad "it can be installed"
fresh; press "Remove the one that is here"; never "removing asks first" "v['do'] == 'remove'"; sleep 0.3; shot file-remove
press "Remove"; asked "then does" "v['do'] == 'remove' and v['id'] == 'org.example.reader'"
until_ 4 place "Install" >/dev/null && ok "and the other can go on" || bad "no Install"
file newer-android.apk "one that cannot run here"; until_ 4 place "It can’t go on this phone" >/dev/null; sleep 0.3; shot file-problem
[ -z "$(place "Install")" ] && ok "cannot be installed" || bad "it can be"
file damaged.apk "one that is no app"; until_ 4 place "This file can’t be installed" >/dev/null && ok "says so" || bad "it says nothing"; sleep 0.3; shot file-damaged
press "Back"; page "back" HomePage

echo "── from outside ──"
"$root/bin/rime-apps" show flathub org.gnome.Fractal; page "another program can show an app" AppInfoPage
want "that one" "s['pages'] == ['HomePage', 'AppInfoPage']"
fresh; "$root/bin/rime-apps" search podcasts; page "or a search" HomePage; asked "for what it says" "v['do'] == 'search' and v['text'] == 'podcasts'"

echo "── the log ──"
if grep -E "TypeError|ReferenceError|is not a type|Binding loop|Unable to assign|Cannot (read|assign|call|open)|src/apps/.*(WARN|rror)" "$W/qs.log" | grep -v nowhere.png; then bad "QML complaints (above)"; else ok "no QML complaint in the whole run"; fi
[ -z "$(headless_privileged_calls)" ] && ok "no privilege helper was called" || bad "privileged calls: $(headless_privileged_calls)"
fi

if [ "${1:-}" != alone ]; then
echo "── in the phone's shell ──"
mkdir -p "$XDG_DATA_HOME/applications"
printf '[Desktop Entry]\nType=Application\nName=Fractal\nExec=/usr/bin/flatpak run --branch=stable --file-forwarding org.gnome.Fractal @@u %%U @@\n' > "$XDG_DATA_HOME/applications/org.gnome.Fractal.desktop"
phone_shell_start "$root/dots-extra/store-app/org.rimeos.Apps.desktop"
press() { phone_press "$1"; }
# The colour at the right of the glass, <y> down: 90 is the clock's strip, 105 the app.
dot() { PATH="${PATH#"$W/bin:"}" grim -s 1 -g "$((1000 * 2 / 5)),$(($1 * 2 / 5)) 1x1" -t ppm - | tail -c 3 | od -An -tu1 | tr -d ' \n'; }
plain() { [ "$(dot 90)" = "$(dot 105)" ]; }
shot phone-home; p tap 134 2195
if until_ 15 phone "s['view'] == 'app' and s['apps'] == ['org.rimeos.Apps'] and not s['moving']"; then ok "its icon opens it, under its own name"; else bad "the icon (the shell: $("$root/bin/rime-shell-mobile" ipc call mobile status 2>/dev/null))"; fi
page "on its first page" HomePage; until_ 4 place "Podcasts" >/dev/null; sleep 0.5; shot phone-app
still "which draws nothing while nothing changes"
press "Search apps"; until_ 4 phone "s['keyboard']" && ok "searching brings the phone's keyboard" || bad "no keyboard"
sleep 0.4; for c in p o d; do key "$c"; done
asked "which types into it" "v['do'] == 'search' and v['text'].lower() == 'pod'"; until_ 4 place "Podcasts" >/dev/null; sleep 0.3; shot phone-search
want "with room made for it" "s['width'] == 432 and 560 < s['height'] < 700"
still "nor does the search, cursor and all"
press "Podcasts"; page "an app" AppInfoPage
until_ 4 phone "not s['keyboard']" && ok "and the keyboard goes" || bad "the keyboard stayed"
until_ 4 place "Get, 182 MB" >/dev/null; sleep 0.3; shot phone-page
still "nor does an app's page"
follows "Get, 182 MB"; page "which is still the page" AppInfoPage
until_ 3 plain && ok "and the clock's strip has the page's colour" || bad "the strip is $(dot 90), the page $(dot 105)"
pagecolour="$(dot 105)"
still "and still again"
p swipe 5 1200 400 1200 150; page "and back with a swipe from the side" HomePage
p swipe 5 1200 400 1200 150; sleep 0.4; want "which stays on the first page" "s['pages'] == ['HomePage']"
until_ 3 plain && [ "$(dot 90)" != "$pagecolour" ] && ok "with the cover's colour over it again" || bad "the strip is $(dot 90), the cover $(dot 105), a page $pagecolour"
echo "── from the shell ──"
drawer() { until_ 5 phone "s['view'] == 'app' and not s['moving']"; sleep 0.3; p swipe 540 2385 540 1300 120; until_ 5 phone "s['view'] == 'home' and not s['moving']"; sleep 0.4; p swipe 540 1500 540 500 150; until_ 4 phone "s['drawer'] == 1"; sleep 0.4; }
drawer; p hold 392 376 700; until_ 3 phone "s['sheet'] == 'app'"; sleep 0.4; shot phone-sheet
p tap 540 2150; page "an app that came from here is updated or removed here" AppInfoPage
want "on its own page" "s['pages'] == ['HomePage', 'AppInfoPage']"; sleep 0.5; shot phone-sheet-app
drawer; p tap 540 2195; until_ 4 phone "s['keyboard']"; sleep 0.4; for c in z e b r a; do key "$c"; done; sleep 0.4; shot phone-drawer-none
fresh; p tap 540 1459; asked "what the drawer has not got is looked for here" "v['do'] == 'search' and v['text'].lower() == 'zebra'"
page "in the search" HomePage; sleep 0.4; shot phone-drawer-search
fi
phone_app_end
