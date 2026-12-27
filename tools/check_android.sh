#!/usr/bin/env bash
# Launch only in a clean, disposable Android emulator on a hosted CI runner.
set -euo pipefail
test "$GITHUB_ACTIONS" = true
export PATH="$ANDROID_HOME/emulator:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
export ANDROID_AVD_HOME="$RUNNER_TEMP/avd"
mkdir -p "$ANDROID_AVD_HOME" build/screens
system="system-images;android-35;google_apis;x86_64"
sdkmanager "$system" "emulator" >/dev/null
echo no | avdmanager create avd --name AdAstra --package "$system" --force >/dev/null
if [[ -c /dev/kvm && ! -w /dev/kvm ]]; then
  sudo chgrp "$(id -gn)" /dev/kvm
  sudo chmod g+rw /dev/kvm
fi
# Android's legacy SwiftShader translator rejects Godot GLES3 uniform blocks.
# Use the host Mesa software rasterizer in a private virtual X display.
export LIBGL_ALWAYS_SOFTWARE=1
export GALLIUM_DRIVER=llvmpipe
adb start-server
emulator -avd AdAstra -no-audio -no-window -no-snapshot -no-boot-anim -memory 3072 -cores 2 -gpu host -feature -Vulkan -port 5554 > "$RUNNER_TEMP/avd.txt" 2>&1 &
emulator_pid=$!
export ANDROID_SERIAL=emulator-5554
cleanup() {
  if (( $? != 0 )); then grep -v 'pubkey' "$RUNNER_TEMP/avd.txt" | tail -25; fi
  adb emu kill || true
  rm -f "$RUNNER_TEMP/android-arm64.apk" "$RUNNER_TEMP/android-x86.apk"
}
trap cleanup EXIT
for i in {1..100}; do
  if ! kill -0 "$emulator_pid"; then exit 1; fi
  if adb shell getprop sys.boot_completed 2>/dev/null | grep -q 1; then break; fi
  sleep 2
done
adb shell getprop sys.boot_completed | grep -q 1
sleep 6
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
adb shell wm size 720x1600
adb shell wm density 280
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
app=com.example.adastra
abis="$(adb shell getprop ro.product.cpu.abilist)"
echo "Available ABIs $abis"
# Exercise the release build on the emulator's native ABI, without a second
# translation layer. ARM64 is checked separately for installability.
if [[ $abis == *arm64-v8a* ]]; then
  adb install -r -t "$RUNNER_TEMP/android-arm64.apk"
  adb uninstall "$app"
fi
apk="$RUNNER_TEMP/android-x86.apk"
echo "Installing $apk"
adb install -r -t "$apk"
adb logcat -c
adb shell monkey -p "$app" -c android.intent.category.LAUNCHER 1
sleep 10
pid="$(adb shell pidof -s "$app" || true)"
# Require the actual game colours in distinct parts of the display. A static
# system message or a black frame must not count as a successful launch.
capture() {
  local file="build/screens/$1.png"
  for attempt in {1..18}; do
    if [[ -z "$pid" || "$(adb shell pidof -s "$app" || true)" != "$pid" ]]; then break; fi
    if adb exec-out screencap > "$RUNNER_TEMP/render.raw" && python3 tools/check_frame.py "$1" < "$RUNNER_TEMP/render.raw"; then
      adb exec-out screencap -p > "$file"
      echo "Verified $1"
      return 0
    fi
    # Some emulator images still show Android's one-time fullscreen notice.
    if [[ $1 == 11_* && $attempt == 3 ]]; then adb shell input tap 616 332 || true; fi
    sleep 2
  done
  adb exec-out screencap -p > "$file" || true
  adb logcat -d | grep -Ei 'Godot|FATAL EXCEPTION|AndroidRuntime|Fatal signal|libEGL|vulkan' | tail -65 || true
  return 1
}
capture 11_Android_Home
adb shell input tap 360 1070
sleep 1
capture 12_Android_Launch
adb shell input tap 360 800
sleep 1
capture 13_Android_Flight
adb logcat -d --pid="$pid" > "$RUNNER_TEMP/game-log.txt"
if grep -E 'SCRIPT ERROR:|SHADER ERROR:|Program linking failed|FATAL EXCEPTION|Failed to load (scene|script|resource)' "$RUNNER_TEMP/game-log.txt"; then exit 1; fi
echo 'Android launch and flight screenshots recorded.'
