#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-camera-app-test.sh: the Camera app (app-camera.qml), driven by a finger.
#
#  The whole app with its real plugin, on made-up cameras: the frames are
#  computed raw ones (RIME_CAMERA_FAKE=scene, src/native/camera/source-fake.cpp)
#  and everything after them is what a phone runs. Photos are really developed
#  and films really encoded, and what lands on the disk is looked at. With
#  `phone`, only the last part: the app in the phone's whole shell.
#
#  RIME_CAMERA_IMPORTS names a directory with Rime/Camera in it, built already,
#  and RIME_PHOTO the program that develops photos; without them both are built
#  here (MOC, RCC, QSB, pkg-config, a C++ compiler). SHOTS=<dir> keeps a picture
#  of every screen. RIME_TOUCH_SHIM as in run-mobile-shell-test.sh.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 ffmpeg ffprobe gio
app=rime-camera-app target=camera suite=run-camera-app-test
# shellcheck source=tests/lib/phone-app.sh
. "$here/lib/phone-app.sh"
phone_app_begin
headless_rime_palette dark
# Rime's own wallpaper, as a phone has: it decides the one colour.
printf '{"currentWall":"%s/src/mobile/wallpaper.jpg"}' "$root" > "$HOME/.config/rime-shell/src/user_data/wallpaper.json"

imports="${RIME_CAMERA_IMPORTS:-}"
if [ -z "$imports" ]; then
    lib="$(pkg-config --variable=libexecdir Qt6Core 2>/dev/null)"
    [ -x "${MOC:-$lib/moc}" ] || { echo "SKIP: no moc to build the plugin with"; exit 0; }
    imports="$W/imports"; "$root/src/native/camera/build-camera.sh" "$imports" "${MOC:-$lib/moc}" "${RCC:-$lib/rcc}" "${QSB:-qsb}" || { echo "FAIL: the plugin did not build"; exit 1; }
fi
if [ -z "${RIME_PHOTO:-}" ]; then
    RIME_PHOTO="$W/rime-photo"; "$root/src/native/camera/build-photo.sh" "$RIME_PHOTO" || { echo "FAIL: rime-photo did not build"; exit 1; }
fi
export RIME_PHOTO QML_IMPORT_PATH="$imports${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
export RIME_CAMERA_FAKE="${RIME_CAMERA_FAKE:-scene}" RIME_CAMERA_FAKE_FPS="${RIME_CAMERA_FAKE_FPS:-15}"
# The live picture needs a graphics card, or one computed: never Qt's own painter.
export LC_ALL=C.UTF-8 RIME_SHELL_DIR="$root" RIME_PHONE=1 LIBGL_ALWAYS_SOFTWARE=1
unset QT_QUICK_BACKEND
folder="$HOME/Pictures/Camera"
newest() { find "$folder" -name "*.$1" -printf '%f\n' 2>/dev/null | sort | tail -1; }
count() { find "$folder" -name "*.$1" 2>/dev/null | wc -l; }
has() { [ "$(count "$1")" -ge "$2" ]; }
size() { ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$folder/$1"; }
fits() { python3 -c 'import sys
w, h = map(int, sys.argv[1].split("x")); sys.exit(0 if abs(h / w - eval(sys.argv[2])) < 0.02 else 1)' "$(size "$1")" "$2"; }

phone_app_start
# What keeps the phone awake, for as long as it does.
printf '#!/bin/sh\n[ "$1 $2" = "--what=sleep:idle --mode=block" ] || exit 1\nshift 4; touch "%s/held"; "$@"; rm -f "%s/held"\n' "$W" "$W" > "$W/bin/systemd-inhibit"; chmod +x "$W/bin/systemd-inhibit"
# The torch the kernel lists, and what is asked of it and of the screen's light.
mkdir -p "$W/leds/white:torch"; echo 0 > "$W/leds/white:torch/brightness"; echo 255 > "$W/leds/white:torch/max_brightness"; export RIME_LEDS_DIR="$W/leds"; : > "$W/light.log"
printf '#!/bin/sh\n[ "$*" = "-c backlight get" ] && echo 40\necho "$*" >> "%s/light.log"; date +%%s%%N >> "%s/light.times"\n' "$W" "$W" > "$W/bin/brightnessctl"; chmod +x "$W/bin/brightnessctl"
# A pair of earbuds that sends left and right by themselves, and a phone's one
# microphone: a different tone in each ear.
sound=""
if command -v pipewire >/dev/null && command -v wireplumber >/dev/null && command -v pw-link >/dev/null; then
    export PIPEWIRE_RUNTIME_DIR="$XDG_RUNTIME_DIR"
    pipewire > "$W/pipewire.log" 2>&1 & sound="$!"
    until_ 5 test -S "$XDG_RUNTIME_DIR/pipewire-0"; wireplumber > "$W/wireplumber.log" 2>&1 & sound="$sound $!"; sleep 1.5
    node() { pw-cli create-node adapter "{ factory.name=support.null-audio-sink node.name=$1 node.description=\"$2\" media.class=Audio/Source/Virtual audio.position=[$3] audio.channels=$4 object.linger=true ${5:-} }" >/dev/null; }
    node ears "Test earbuds" "FL FR" 2 device.api=bluez5; node phone-mic "Phone" MONO 1
    ffmpeg -v error -f lavfi -i "sine=440:d=240:r=48000" -f lavfi -i "sine=1000:d=240:r=48000" -filter_complex "[0]volume=4[a];[1]volume=2[b];[a][b]join=inputs=2:channel_layout=stereo" "$W/ears.wav"
    pw-play --target 0 -P "{ node.name=feed }" "$W/ears.wav" & sound="$sound $!"
    until_ 5 sh -c 'pw-link -o | grep -q feed:output_FR'
    pw-link feed:output_FL ears:input_FL; pw-link feed:output_FR ears:input_FR; pw-link feed:output_FL phone-mic:input_MONO
fi
cleanup() { # shellcheck disable=SC2086  # process ids
    kill $qs $sound 2>/dev/null; headless_cleanup; }
if [ "${1:-}" != phone ]; then
"$root/bin/rime-camera-app" > "$W/qs.log" 2>&1 & qs=$!
# ── tests ──
if until_ 25 is "s['ready']"; then ok "the live picture comes"; else bad "no picture (state: $(state))"; tail -20 "$W/qs.log"; exit 1; fi
want "in 4 by 3, by itself, with no look" "s['mode'] == 'photo' and s['aspect'] == '4:3' and s['look'] == ''"
want "light and focus settle" "s['now']['settled'] and s['now']['focused']"; sleep 0.6; shot photo

echo "── a photo ──"
press "Take a photo"
if until_ 20 has jpg 1; then ok "a press saves a photo"; else bad "no photo came"; fi
a="$(newest jpg)"; fits "$a" "4/3" && ok "as upright and as tall as the live picture" || bad "the photo is $(size "$a")"
press "Look Slide"; want "a tap puts a look on" "s['look'] == 'slide'"
press "Look Slide"; want "and another opens how strong it is" "s['tray'] == 'strength'"
# Unhurried: a list starts from the first movement it sees, and on a busy machine
# that is most of a quick one.
swipe 216 690 300 690 900; want "a finger on the scale makes it weaker" "0.2 < s['strength'] < 0.9"; shot strength; press Done
press "Take a photo"; until_ 20 has jpg 2; b="$(newest jpg)"
differ() { ffmpeg -v error -i "$folder/$1" -i "$folder/$2" -filter_complex "[0][1]scale2ref[a][b];[a][b]blend=all_mode=difference,scale=64:64,signalstats,metadata=print:key=lavfi.signalstats.SATAVG:file=-" -f null - | sed -n 's/.*SATAVG=//p' | awk '{exit !($1 > 0.5)}'; }
[ "$a" != "$b" ] && differ "$a" "$b" && ok "the look is in the photo" || bad "the photo has no look on it"
press "Flash, off"; press "Flash, auto"; shot flash; : > "$W/light.log"; : > "$W/light.times"
"$root/bin/rime-camera-app" ipc call camera press; "$root/bin/rime-camera-app" ipc call camera press
until_ 20 has jpg 3 && sleep 1.5; [ "$(count jpg)" = 3 ] && ok "a key takes one, and a held key no more" || bad "$(count jpg) photos after a key"

lights="$(tr '\n' ' ' < "$W/light.log")"; [ "$lights" = "-q -c leds -d white:torch set 100% -q -c leds -d white:torch set 0 " ] && ok "the flash is lit for it, and goes out" || bad "the flash did: $lights"
awk '{ t[NR] = $1 } END { s = (t[2] - t[1]) / 1e9; printf "  lit for %.2f s\n", s; exit !(NR == 2 && s < 2) }' "$W/light.times" && ok "and not for long" || bad "the flash stays lit"

echo "── a finger on the picture ──"
t tap 150 300; want "it looks there" "s['now']['held']"; shot spot
swipe 150 300 150 220 900; want "up makes it lighter" "s['ev'] > 0.5"
# Finder.qml calls it a long touch after 0.45 s. A stalled runner can deliver the
# press and the release together, which is a tap, so hold for much longer than that.
hold 250 350 2000; want "a long touch holds light and focus" "s['locked']"; shot held
t tap 200 300; want "and a tap lets them go" "not s['locked'] and s['ev'] == 0 and not s['now']['held']"
press "Zoom 2"; want "twice as near" "s['zoom'] == 2"
press "Zoom .5"; want "the wide camera" "s['zoom'] < 1 and s['ready']"; press "Zoom 1"
swipe 320 300 120 300 150; want "sideways is the next way" "s['mode'] == 'video'"

echo "── a film ──"
# A film has its name from the moment it is begun, and can be read once it is finished.
whole() { has mp4 "$1" && [ -n "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$folder/$(newest mp4)" 2>/dev/null)" ]; }
press Looks
want "the camera is ready for it" "s['ready']"; sleep 0.4; shot video-looks
wtype -s 200 -k Escape; want "back closes the looks" "s['tray'] == 'usual'"; shot video
press "Start filming"; want "it films" "s['filming'] and s['filmed'] > 1.5"; shot filming
[ -e "$W/held" ] && ok "and the phone is kept awake for it" || bad "nothing keeps the phone awake"
press "Stop filming"
if until_ 10 whole 1; then ok "and the film is saved"; else bad "no film came"; fi
until_ 5 test ! -e "$W/held" && ok "and the phone may sleep again" || bad "the phone is still kept awake"
f="$(newest mp4)"; [ "$(size "$f")" = 1080x1920 ] && ok "upright, 1080 by 1920" || bad "the film is $(size "$f")"
ffmpeg -v error -i "$folder/$f" -f null - 2>"$W/bad" && [ ! -s "$W/bad" ] && ok "every picture of it can be read" || bad "the film is broken: $(head -3 "$W/bad")"
press Settings; press 60; press Done; press "Start filming"; until_ 8 is "s['filming'] and s['filmed'] > 0.7"; press "Stop filming"; until_ 10 whole 2
f="$(newest mp4)"; rate="$(ffprobe -v error -select_streams v -show_entries stream=r_frame_rate -of csv=p=0 "$folder/$f")"
[ "$rate" = 60/1 ] && ok "one of 60 pictures a second is that" || bad "a film of 60 has $rate"
press Settings; press 30; press Done

echo "── left and right ──"
if [ -n "$sound" ]; then
    press Microphone; press "Test earbuds, Left and right, 48 kHz"; sleep 0.4; shot microphone; press Done
    want "a level for each ear" "s['level'].get('channels') == 2 and s['level']['left'] > 0.05 and s['level']['right'] > 0.05"
    press "Start filming"; want "it films with them" "s['filming'] and s['filmed'] > 2"; shot binaural; press "Stop filming"
    until_ 10 has mp4 3; ffmpeg -v error -i "$folder/$(newest mp4)" -ss 0.5 -f f32le -ar 48000 - 2>/dev/null > "$W/heard"
    if python3 - "$W/heard" <<'PY'
import array, cmath, sys
a = array.array("f", open(sys.argv[1], "rb").read()); n = 24000
def much(ear, hz): return abs(sum(a[2 * i + ear] * cmath.exp(-2j * cmath.pi * hz * i / 48000) for i in range(n))) / n
l, r = (much(0, 440), much(0, 1000)), (much(1, 440), much(1, 1000))
sys.exit(0 if l[0] > 50 * l[1] and r[1] > 50 * r[0] and l[0] > 0.02 and r[1] > 0.02 else 1)
PY
    then ok "and each ear has only its own sound in the film"; else bad "left and right are mixed"; fi
    # PipeWire says of a made-up microphone that it is a piece late when it isn't: with short pieces that is 11 ms.
    pw-metadata -n settings 0 clock.force-quantum 512 >/dev/null
    # Earbuds over Bluetooth that are 230 ms late and don't say so, and somebody talking.
    node late-ears "Late earbuds" "FL FR" 2 device.api=bluez5
    python3 - "$W/talk.wav" <<'PY'
import array, random, sys, wave
random.seed(4); n = 48000 * 60; late = 48000 * 230 // 1000; voice = array.array("h", bytes(2 * n)); level = want = low = phase = 0; pitch = 140
for i in range(n):
    if i % 7200 == 0: want = 0 if random.random() < .35 else random.random(); pitch = random.uniform(100, 220)
    level += (want - level) * .002; phase = (phase + pitch / 48000) % 1; low += .25 * (random.gauss(0, 1) - low)
    voice[i] = max(-32000, min(32000, int(14000 * level * (phase - .5 + .5 * low))))
both = array.array("h", bytes(4 * n)); both[0::2] = voice; both[1::2] = array.array("h", bytes(2 * late)) + voice[:-late]
w = wave.open(sys.argv[1], "wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000); w.writeframes(both.tobytes())
PY
    pw-link -d feed:output_FL phone-mic:input_MONO
    pw-play --target 0 -P "{ node.name=talk }" "$W/talk.wav" & sound="$sound $!"
    until_ 5 sh -c 'pw-link -o | grep -q talk:output_FR'
    pw-link talk:output_FL phone-mic:input_MONO; pw-link talk:output_FR late-ears:input_FL; pw-link talk:output_FR late-ears:input_FR
    press Microphone; press "Late earbuds, Left and right, 48 kHz"; press Done
    press "Start filming"; until_ 25 is "s['filming'] and s['filmed'] > 9"; press "Stop filming"
    kept="${XDG_CONFIG_HOME:-$HOME/.config}/rime-camera/settings.json"
    matched() { python3 -c 'import json, sys; sys.exit(not any(abs(v - 230) < 14 for v in json.load(open(sys.argv[1]))["lates"].values()))' "$kept"; }
    if until_ 10 matched && whole 4; then ok "earbuds that are late are found out with the phone's own microphone"; else bad "not found out: $(cat "$kept")"; fi
    # Nothing was known when it began, so all of its sound was moved once it had ended, and it was listened to for that much longer.
    moved() { python3 - "$folder/$(newest mp4)" "$kept" <<'PY'
import json, subprocess, sys
ask = lambda *w: subprocess.run(["ffprobe", "-v", "error", *w, "-of", "csv=p=0", sys.argv[1]], capture_output=True, text=True, check=True).stdout.split()
first = float(ask("-select_streams", "a", "-show_entries", "packet=pts_time")[0].strip(","))
length = {k: float(v) for k, v in (x.split(",")[:2] for x in ask("-show_entries", "stream=codec_type,duration"))}
late = list(json.load(open(sys.argv[2]))["lates"].values())[0] / 1000
print(first, length, late); sys.exit(0 if abs(first + late) < 0.003 and abs(length["video"] - length["audio"]) < 0.08 else 1)
PY
    }
    until_ 10 moved > "$W/moved" 2>&1 && ok "and the film's sound is moved back by as much" || bad "the film's sound was not moved ($(tail -1 "$W/moved"))"
    press Microphone; sleep 0.4; shot late; press Done
else echo "  SKIP  no PipeWire here"; fi
echo "── the other ways ──"
press Pro; press ISO; swipe 200 690 120 690 900; want "ISO by hand" "s['iso'] > 50 and s['now']['iso'] > 60"; shot pro
press "ISO by itself"; want "and by itself" "s['iso'] == 0"
press Long; press "Light trails"; press 1; want "light trails for a second" "s['mode'] == 'long'"; shot long
press "Take a photo"; if until_ 5 is "s['progress'] > 0"; then ok "it says how far it is"; else bad "no progress"; fi
until_ 25 has jpg 4 && ok "and the photo comes" || bad "no long photo"
press Night; press "Take a photo"; until_ 30 has jpg 5 && ok "a night photo" || bad "no night photo"

echo "── settings ──"
press Photo; press Settings; want "they open" "s['options'] == 'all'"; shot settings
press Merged; press Done; press "Shape, 4:3"; press "1:1"; press "Shape, 1:1"; want "and close" "s['options'] == '' and s['aspect'] == '1:1'"
press "Take a photo"; until_ 25 has jpg 6; until_ 5 has dng 1 && ok "the raw one is beside it" || bad "no DNG"
fits "$(newest jpg)" "1" && ok "and the photo is square" || bad "it is $(size "$(newest jpg)")"
press Video; press "Shape, 16:9"; press Wide; want "films have a shape of their own" "s['filmAspect'] == '2.39:1' and s['aspect'] == '1:1'"; shot shape
films="$(count mp4)"; press "Start filming"; until_ 9 is "s['filming'] and s['filmed'] > 0.7"; press "Stop filming"; until_ 10 whole $((films + 1))
[ "$(size "$(newest mp4)")" = 800x1920 ] && ok "and the film has it" || bad "it is $(size "$(newest mp4)")"
press "Shape, Wide"; press "16:9"; press Photo; press Settings
if is "'heic' in s['formats']"; then
    press HEIC; press "One frame"; press Done; press "Take a photo"; until_ 30 has heic 1 && until_ 5 has dng 2 && ok "a HEIC, and one frame of the sensor" || bad "no HEIC"
    press "The last picture"; until_ 10 sh -c 'ls "${XDG_CACHE_HOME:-$HOME/.cache}"/rime-camera/posters/*.heic.jpg >/dev/null 2>&1' && ok "which can be looked at" || bad "it can't be shown"
    shot heic; press "Back to the camera"; until_ 10 is "s['ready']"; press Settings
else echo "  SKIP  this rime-photo has no HEIC"; fi
press JPEG; press No; press Done; want "and back to a JPEG" "s['format'] == 'jpg' and s['raw'] == '' and s['options'] == ''"
press "Timer, off"; press "Take a photo"; want "the timer counts" "s['count'] > 0"; shot timer
press "Stop the timer"; want "and stops" "s['count'] == 0"
press "Use the front camera"; want "the front camera" "s['front'] and s['ready']"; sleep 0.5; shot front
: > "$W/light.log"; photos="$(count jpg)"; press "Take a photo"; want "the screen is its flash" "s['glow']"; want "and is itself again" "not s['glow']"; until_ 5 grep -q "set 40" "$W/light.log"
[ "$(tr '\n' ' ' < "$W/light.log")" = "-c backlight get -q -c backlight set 100% -q -c backlight set 40 " ] && ok "as bright as it gets, and then as before" || bad "the screen's light: $(tr '\n' ' ' < "$W/light.log")"
until_ 20 has jpg $((photos + 1)); press "Flash, on"; press "Use the back camera"

echo "── a look of one's own ──"
mkdir -p "$HOME/Downloads"
python3 - "$HOME/Downloads/Red only.cube" <<'PY'
import sys
with open(sys.argv[1], "w") as f:
    f.write("LUT_3D_SIZE 2\n" + "".join("%d 0 0\n" % (i & 1) for i in range(8)))
PY
echo "nothing" > "$HOME/Downloads/broken.cube"
want "the camera is back" "s['ready'] and not s['front']"
for _ in 1 2 3; do swipe 380 640 60 640 150; sleep 0.4; done
press "Add a look"; press "broken, In Downloads"; want "it is read" "not s['adding']"; sleep 0.4; shot looks
is "s['options'] == 'looks'" && ok "a file that isn't a look is refused" || bad "it took a broken file"
press "Red only, In Downloads"; want "a real one is put on" "s['look'].endswith('/Red only.cube') and s['options'] == ''"
press "Take a photo"; until_ 25 has jpg 8
ffmpeg -v error -i "$folder/$(newest jpg)" -vf scale=1:1 -f rawvideo -pix_fmt rgb24 - | python3 -c 'import sys; r, g, b = sys.stdin.buffer.read(3); sys.exit(0 if r > 30 and g < 12 and b < 12 else 1)' && ok "and the photo is all red" || bad "the photo doesn't have it"

echo "── a whole zip of them ──"
python3 - "$HOME/Downloads/Coast_Pack.zip" <<'PY'
import sys, zipfile
def cube(f): return "LUT_3D_SIZE 2\n" + "".join("%g %g %g\n" % f(i & 1, i >> 1 & 1, i >> 2) for i in range(8))
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("Coast Pack/LUT - Low tide 10.cube", cube(lambda r, g, b: (0, 0, b)))
    z.writestr("Coast Pack/LUT - Low tide 2.cube", cube(lambda r, g, b: (0, g, 0)))
    z.writestr("Coast Pack/LUT - Bare.cube", cube(lambda r, g, b: (g, g, g)))
    z.writestr("Coast Pack/LUT - Bare again.cube", cube(lambda r, g, b: (g, g, g)))
    z.writestr("Coast Pack/LUT - Cut short.cube", "LUT_3D_SIZE 2\n0 0 0\n")
    # One that would land outside is refused, as is one that is cut short.
    z.writestr("../../../LUT - Way out.cube", cube(lambda r, g, b: (r, 0, 0)))
    z.writestr("Coast Pack/preset.xmp", "x"); z.writestr("__MACOSX/._LUT - Bare.cube", "x")
PY
have="$(state | python3 -c 'import json, sys; print(json.load(sys.stdin)["looks"])')"
"$root/bin/rime-camera-app" "$HOME/Downloads/Coast_Pack.zip"
want "opened from Files, its looks are added, each once" "s['looks'] == $have + 3 and '/looks/' in s['look']"
[ -z "$(find "$HOME" -maxdepth 6 -name '*Way out.cube' -not -path '*/rime-camera/looks/*' 2>/dev/null)" ] && ok "none of them outside the folder of looks" || bad "a look got out of its folder"
sleep 0.4; shot pack
press "Rime"; press "Look Slide"; want "Rime's own have their row" "s['look'] == 'slide'"
press "Look Slide"; press "Keep it under Liked"; shot liked; press "Done"; press "Liked"; press "Look Slide"; want "a liked one is under Liked" "s['tray'] == 'strength'"
press "Done"; press "Yours"; press "Look Red only"; want "one kept by itself is under Yours" "s['look'].endswith('/Red only.cube')"

echo "── what was taken ──"
press "The last picture"; want "it opens, and the camera is let go of" "s['viewer'] and not s['active']"; sleep 0.8; shot viewer
n="$(count jpg)"; press "Move to the bin"; until_ 5 sh -c "[ \$(find '$folder' -name '*.jpg' | wc -l) -lt $n ]" && ok "into the bin" || bad "it is still there"
[ "$(find "$XDG_DATA_HOME/Trash/files" -type f 2>/dev/null | wc -l)" -ge 1 ] && ok "from where it can be had back" || bad "the bin is empty"
swipe 200 300 210 700 150; want "pulled down, the camera is back" "not s['viewer'] and s['ready']"

echo "── left and opened again ──"
sleep 0.6; times="$("$root/bin/rime-camera-app" ipc call camera times)"
kill "$qs"; wait "$qs" 2>/dev/null; cat "$W/qs.log" > "$W/first.log"
# As the Pixel 7a's graphics driver is: desktop OpenGL, and no newer than 3.1.
force_gl_renderer="Mali-G710 MC7 (Panfrost)" MESA_GL_VERSION_OVERRIDE=3.1 MESA_GLSL_VERSION_OVERRIDE=140 "$root/bin/rime-camera-app" > "$W/qs.log" 2>&1 & qs=$!
until_ 25 is "s['ready']"; want "look and shape are as they were" "s['look'].endswith('/Red only.cube') and s['aspect'] == '1:1'"
sleep 1; grim "$W/old.png"
# The middle of the picture on the screen: a viewfinder that draws nothing is black there.
bright="$(ffmpeg -v error -i "$W/old.png" -vf "crop=iw/2:iw/2:iw/4:ih*0.25,format=gray,scale=1:1:flags=area" -f rawvideo - | od -An -tu1 | tr -d ' ')"
[ "${bright:-0}" -gt 6 ] && "$root/bin/rime-camera-app" ipc call camera times | grep -q '"broken":false' && ok "an older OpenGL draws the live picture too" || bad "on an older OpenGL the picture is $bright bright: $("$root/bin/rime-camera-app" ipc call camera times)"
grep -q '"thorough":true' <<< "$times" && "$root/bin/rime-camera-app" ipc call camera times | grep -q '"thorough":false' && ok "and that phone's films get the quick denoising" || bad "the denoising isn't chosen by the graphics: $times"
kill "$qs"; wait "$qs" 2>/dev/null

RIME_CAMERA_FAKE=/nonexistent "$root/bin/rime-camera-app" >> "$W/qs.log" 2>&1 & qs=$!
want "without a camera it says so" "not s['ready'] and s['error'] != ''"; shot none

sleep 0.3; kill "$qs"; wait "$qs" 2>/dev/null; qs=""
fi

echo "── in the phone's own shell ──"
export PATH="$root/bin:$PATH"
phone_shell_start "$root/dots-extra/camera-app/org.rimeos.Camera.desktop"
shell_() { "$root/bin/rime-shell-mobile" ipc call mobile "$@"; }
shell_ open org.rimeos.Camera >/dev/null; until_ 20 is "s['ready']" && until_ 5 phone "s['view'] == 'app'" && ok "it opens from its icon" || bad "it did not open"
until_ 5 is "s['frames'] > 5" && ok "with its live picture" || bad "nothing is drawn of the live picture"; n="$(count jpg)"; shot phone
shell_ volume up; until_ 25 has jpg $((n + 1)) && ok "a volume key is its shutter" || bad "the volume key took no photo"
shell_ home; until_ 5 is "not s['active']" && ok "away from it, the camera is let go of" || bad "the camera is still on behind home"
still "and nothing is drawn"
"$root/bin/rime-camera-app" kill >/dev/null 2>&1

cat "$W"/first.log "$W"/qs.log "$W/shell.log" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | grep -E "TypeError|ReferenceError|Binding loop|Cannot read propert|Unable to assign|is not a type|scene: @src.(apps|mobile)" && bad "script errors" || ok "no script errors"
phone_app_end
