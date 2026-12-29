#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-photos-app-test.sh: the Photos app (app-photos.qml), driven by a finger.
#
#  The whole app with its real plugin, on made-up pictures (photos-samples.py),
#  and the real backup, signed in to a stand-in for Google on this machine
#  (photos-google-fake.py). Nothing leaves it. `look`, `google` and `phone` are
#  its three parts, the last of them the app in the phone's whole shell; with no
#  name, or with several, they come one after another.
#
#  RIME_PHOTOS_IMPORTS names a directory with Rime/Photos in it, built already;
#  without it the plugin is built here (MOC, pkg-config, a C++ compiler).
#  SHOTS=<dir> keeps a picture of every screen. RIME_TOUCH_SHIM as in
#  run-mobile-shell-test.sh.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 ffmpeg ffprobe gio
app=rime-photos target=photos suite=run-photos-app-test
# shellcheck source=tests/lib/phone-app.sh
. "$here/lib/phone-app.sh"
phone_app_begin
headless_rime_palette dark
printf '{"currentWall":"%s/src/mobile/wallpaper.jpg"}' "$root" > "$HOME/.config/rime-shell/src/user_data/wallpaper.json"

imports="${RIME_PHOTOS_IMPORTS:-}"
if [ -z "$imports" ]; then
    lib="$(pkg-config --variable=libexecdir Qt6Core 2>/dev/null)"
    [ -x "${MOC:-$lib/moc}" ] || { echo "SKIP: no moc to build the plugin with"; exit 0; }
    imports="$W/imports"; "$root/src/native/photos/build-photos.sh" "$imports" "${MOC:-$lib/moc}" || { echo "FAIL: the plugin did not build"; exit 1; }
fi
export QML_IMPORT_PATH="$imports${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
export LC_ALL=C.UTF-8 RIME_SHELL_DIR="$root" RIME_PHONE=1 LIBGL_ALWAYS_SOFTWARE=1
unset QT_QUICK_BACKEND

# ── what is around it ──
mkdir -p "$W/google"; cp "$here/photos-google-fake.py" "$here/photos-samples.py" "$W/"
ffmpeg -v error -y -f lavfi -i "gradients=s=800x600:c0=0xf0d9a8:c1=0xa3543d:n=2:seed=3" -frames:v 1 "$W/google/picked.jpg"
python3 "$W/photos-samples.py" "$HOME" >/dev/null || { echo "FAIL: no pictures to show"; exit 1; }
# Some are links to one that refuses (headless.sh): not written through.
stub() { rm -f "$W/bin/$1"; printf '#!/bin/sh\n%s\n' "$2" > "$W/bin/$1"; chmod +x "$W/bin/$1"; }
mkdir -p "$W/google" "$W/power/usb"; echo USB > "$W/power/usb/type"; echo 1 > "$W/power/usb/online"
export W KEYRING="$W/keyring" RIME_PHOTOS_TEST_POWER="$W/power" RIME_PHOTOS_BACKUP="$root/bin/rime-photos-backup" RIME_PHOTOS_OPEN="$W/bin/browser" RIME_PHOTOS_EDIT="$W/bin/editor"
stub secret-tool 'case "$1" in store) cat > "$KEYRING";; lookup) [ -e "$KEYRING" ] && cat "$KEYRING";; clear) rm -f "$KEYRING";; esac'
stub busctl 'for w; do last=$w; done; case "$last" in Metered) echo "{\"type\":\"u\",\"data\":4}";; *) echo "{\"type\":\"s\",\"data\":\"802-11-wireless\"}";; esac'
stub notify-send 'echo "$*" >> "$W/notes"'
stub systemd-inhibit 'exec cat'
stub systemctl 'echo "$*" >> "$W/asked-systemd"; exit 1'
stub wl-copy 'cat > "$W/copied"'
stub editor 'printf "%s\n" "$@" > "$W/edited"'
stub xdg-open 'printf "%s\n" "$@" > "$W/played"'
# A person in a browser: signs in when asked to, and otherwise only looks.
stub browser 'printf "%s\n" "$1" >> "$W/opened"; case "$1" in *accounts.google.com*) exec python3 -c "import sys, urllib.request; urllib.request.urlopen(sys.argv[1]).read()" "$1";; esac'
mkfifo "$W/port"; python3 "$W/photos-google-fake.py" "$W/google" > "$W/port" 2>"$W/google.log" & google=$!
read -r port < "$W/port"; export RIME_PHOTOS_TEST_GOOGLE="http://127.0.0.1:$port"
cleanup() { # shellcheck disable=SC2086  # process ids
    kill $qs $google 2>/dev/null; headless_cleanup; }
# The pause is for the app to take the new keyboard's keymap.
goback() { wtype -s 200 -M alt -k Left -m alt; }
opened() { grep -q "$1" "$W/opened" 2>/dev/null; }
trashed() { [ -e "$XDG_DATA_HOME/Trash/files/$1" ]; }

phone_app_start
parts=" ${*:-look google phone} "
part() { case "$parts" in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
open_() { "$root/bin/rime-photos" >> "$W/qs.log" 2>&1 & qs=$!
    if until_ 25 is "s['ready'] and s['count'] > 20"; then ok "the pictures are there"; else bad "no pictures (state: $(state))"; tail -20 "$W/qs.log"; exit 1; fi; }
close_() { sleep 0.3; kill "$qs"; wait "$qs" 2>/dev/null; qs=""; }

if part look; then

echo "── the page of photos ──"
open_
want "a photo and its raw are one, and a file nobody can read is no reason to stop" "s['count'] == 30"; sleep 1; shot photos
swipe 216 760 216 200 200; sleep 0.8; shot scrolled; swipe 216 200 216 800 120; sleep 0.8
press one.jpg; want "a tap opens one" "s['viewer'].endswith('/one.jpg')"; sleep 0.6; shot viewer
t tap 216 400; sleep 0.5; shot bare; t tap 216 400; sleep 0.5
swipe 350 450 90 450 150; want "sideways is the next one" "s['viewer'].endswith('/turned.jpg')"; sleep 0.5; shot turned
swipe 350 450 90 450 150; want "and then the film" "s['viewer'].endswith('/film.mp4')"; sleep 0.5; shot film
press "Play the film"; until_ 3 grep -q film.mp4 "$W/played" && ok "which plays" || bad "nothing plays it"
swipe 216 300 216 700 200; want "pulled down, it goes back to its place" "s['viewer'] == ''"; sleep 0.4; shot back

echo "── what is done with one ──"
press one.jpg; want "open again" "s['viewer'].endswith('/one.jpg')"; press "Edit"
until_ 3 grep -q "/one.dng" "$W/edited" && ok "Darkroom gets the raw" || bad "Darkroom was not given the raw"
press "Share"; want "it asks how" "s['sheet'] == 'share'"; sleep 0.4; shot share
press "Copy, To paste in a message"; until_ 3 grep -q "file:///.*one.jpg" "$W/copied" && ok "copied" || bad "nothing was copied"
press "About it"; want "what it is" "s['sheet'] == 'about'"; sleep 0.4; shot about
goback; want "back closes only that" "s['sheet'] == '' and s['viewer'] != ''"
goback; want "and then the picture" "s['viewer'] == ''"

echo "── searching ──"
press "Search"; sleep 0.8; shot search
typed "yesterday"; want "a day" "s['count'] == 1"; sleep 0.5; shot searched; press "Clear"
press "Films"; want "a kind" "s['count'] == 1"; press "Clear"
typed "old 1"; want "a name" "s['count'] >= 1 and s['count'] < 30"; press "Clear"; typed "zebra"; want "nothing" "s['count'] == 0"; sleep 0.3; shot nothing
goback; want "back ends it" "s['count'] == 30"

echo "── folders ──"
press "Folders"; want "they are there" "s['pages'][-1] == 'FoldersPage'"; sleep 0.8; shot folders
press "Screenshots"; page "one opens" FolderPage; sleep 0.8; shot folder
press "screen.png"; want "with its pictures" "s['viewer'].endswith('/screen.png')"; sleep 0.6; swipe 216 300 216 700 200; want "and back" "s['viewer'] == ''"
press "Back"; want "to the folders" "s['pages'][-1] == 'FoldersPage'"

echo "── opened from elsewhere ──"
mkdir -p "$HOME/Documents"; cp "$HOME/Pictures/Camera/old 2.jpg" "$HOME/Documents/50% plan.jpg"
"$root/bin/rime-photos" "$HOME/Documents/50% plan.jpg"; want "a picture from another folder" "s['viewer'].endswith('/50% plan.jpg')"; sleep 0.6; shot lone
press "Delete"; want "deleting it asks too" "s['sheet'] == 'bin'"; press "Delete from the phone"; want "and leaves the pictures" "s['viewer'] == '' and s['total'] == 30"
"$root/bin/rime-photos" "file://$HOME/Pictures/Camera/old%201.jpg"; want "one of the phone's own" "s['viewer'].endswith('/old 1.jpg')"; goback; want "and back" "s['viewer'] == ''"
close_; "$root/bin/rime-photos" "$HOME/Pictures/Screenshots/screen.png" >> "$W/qs.log" 2>&1 & qs=$!
until_ 20 is "s['viewer'].endswith('/screen.png')" && ok "or the app starts with it" || bad "it did not start with it (state: $(state))"

close_
fi

if part google; then
echo "── Google ──"
open_
press "Google"; want "not connected yet" "s['pages'][-1] == 'GooglePage' and not s['linked']"; sleep 0.5; shot google-before
press "Connect"; page "how to" ConnectPage; sleep 0.4; shot connect
press "Sign in with Google"; until_ 5 place "There is no key in Downloads. It is a file called client_secret, which Google lets you download once." >/dev/null
sleep 0.2; [ ! -e "$KEYRING" ] && ok "without a key it doesn't begin" || bad "it began without a key"
printf '{"installed":{"client_id":"someone","client_secret":"x"}}' > "$HOME/Downloads/client_secret_1.json"
press "Sign in with Google"; want "signed in, and back" "s['linked'] and s['pages'][-1] == 'GooglePage'"; sleep 0.6; shot google
press "Back up now"; until_ 20 is "s['backup']['waiting']['count'] == 0 and not s['backup']['sending']" && ok "everything is sent" || bad "not all was sent (state: $(state))"
sleep 0.5; shot google-done
press "Bring pictures here, To edit in Darkroom, or to have offline"; until_ 15 is "s['total'] == 33" && ok "pictures picked in Google Photos come here" || bad "none came (state: $(state))"

echo "── deleting ──"
press "Photos"; press "one.jpg"; want "one that was sent" "s['viewer'].endswith('/one.jpg')"
press "Delete"; want "it asks first" "s['sheet'] == 'bin'"; sleep 0.4; shot delete-sent
press "Delete from the phone"; want "gone from the page, and the next one is there" "s['total'] == 32 and s['viewer'].endswith('/turned.jpg')"; sleep 0.5; shot deleted
trashed one.jpg && trashed one.dng && ok "into the phone's bin, with its raw" || bad "it is not in the bin"
[ "$(grep -c '"DELETE photoslibrary' "$W/google/state.json")" = 0 ] && ok "Google Photos was not touched" || bad "something was deleted at Google"
swipe 216 300 216 700 200; want "back" "s['viewer'] == ''"; press "Folders"; press "Downloads"; page "one that is not sent" FolderPage; until_ 3 place sent.jpg >/dev/null; sleep 0.4
hold "$(place sent.jpg | cut -d' ' -f1)" "$(place sent.jpg | cut -d' ' -f2)" 800; want "a long touch chooses it" "s['chosen'] == 1"; sleep 0.3; shot chosen
press "Delete what is chosen"; want "and says it is the only one" "s['sheet'] == 'bin'"; sleep 0.4; shot delete-only
press "Keep"; press "Choose none"; want "kept" "s['chosen'] == 0 and s['total'] == 32"; [ -e "$HOME/Downloads/sent.jpg" ] && ok "and still there" || bad "it is gone"
close_
fi

if part phone; then
echo "── in the phone's own shell ──"
export PATH="$root/bin:$PATH"
phone_shell_start "$root/dots-extra/photos-app/org.rimeos.Photos.desktop"
"$root/bin/rime-shell-mobile" ipc call mobile open org.rimeos.Photos >/dev/null; until_ 20 is "s['ready']" && until_ 5 phone "s['view'] == 'app'" && ok "it opens from its icon" || bad "it did not open"
sleep 1; shot phone
still "nothing is drawn while nobody touches it"
"$root/bin/rime-photos" kill >/dev/null 2>&1
fi

# Not every part has every log, and a missing one must not hide what the others say.
{ cat "$W"/qs.log "$W/wayland.log" "$W/shell.log" 2>/dev/null; true; } | sed 's/\x1b\[[0-9;]*m//g' | grep -E "TypeError|ReferenceError|Binding loop|Cannot read propert|Unable to assign|is not a type|scene: @src.(apps|mobile)" && bad "script errors" || ok "no script errors"
phone_app_end
