#!/bin/sh
# emulator-test.sh <API level> <folder for its pictures>: the whole app in a virtual phone. Needs ANDROID_HOME, gradle and KVM.
set -eu
api="$1" out="$2"; here="$(cd "$(dirname "$0")" && pwd)"; sdk="$ANDROID_HOME"; adb="$sdk/platform-tools/adb"
mkdir -p "$out"
# The two tools each have their own idea of where virtual phones are.
ANDROID_AVD_HOME="$(mktemp -d)"; export ANDROID_AVD_HOME
image="system-images;android-$api;google_apis;x86_64"
yes | "$sdk/cmdline-tools/latest/bin/sdkmanager" --install emulator platform-tools "$image" > /dev/null
echo no | "$sdk/cmdline-tools/latest/bin/avdmanager" create avd -f -n rime -k "$image" -d pixel_7 > /dev/null
"$sdk/emulator/emulator" -avd rime -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect -camera-back virtualscene -camera-front emulated -memory 4096 -cores 4 > "$out/emulator.txt" 2>&1 &
phone=$!
trap 'timeout 60 "$adb" logcat -d > "$out/log.txt" 2>/dev/null || true; timeout 20 "$adb" emu kill > /dev/null 2>&1 || true; sleep 5; kill -9 $phone 2>/dev/null || true' EXIT
timeout 120 "$adb" wait-for-device
for _ in $(seq 150); do [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 2; done
echo "started: $(date +%T)"
"$adb" shell 'settings put global window_animation_scale 0; settings put global transition_animation_scale 0; settings put global hide_error_dialogs 1; input keyevent 82; wm dismiss-keyguard; logcat -G 16M'
"$adb" install -g "$here/app/build/outputs/apk/debug/app-debug.apk" > /dev/null
"$adb" install "$here/app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk" > /dev/null
"$adb" shell dumpsys media.camera | grep -E "Camera [0-9]+|hardwareLevel|availableCapabilities" -A1 | head -40 > "$out/cameras.txt" || true
# A phone that has just started is busy with itself, and has no graphics chip to help it.
sleep 45
# What is said comes as it happens, and a phone that hangs is given up.
timeout 1200 "$adb" shell am instrument -w -r org.rimeos.camera.test/androidx.test.runner.AndroidJUnitRunner | tee "$out/result.txt" | grep --line-buffered -E "^INSTRUMENTATION_STATUS(: test=|_CODE)" | while read -r l; do echo "$(date +%T) $l"; done || true
timeout 120 "$adb" pull /sdcard/Android/data/org.rimeos.camera/files/screens "$out/" > /dev/null || true
grep -E "^(INSTRUMENTATION_STATUS: test=|INSTRUMENTATION_STATUS_CODE|There|OK|Tests run|Time)" "$out/result.txt" | uniq
grep -q "^OK (" "$out/result.txt" || { grep -A12 "INSTRUMENTATION_STATUS: stack=\|shortMsg" "$out/result.txt" | head -120; exit 1; }
