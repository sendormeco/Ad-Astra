#!/usr/bin/env bash
# Run from the checkout root after installing Godot 4.3 and its export templates.
set -euo pipefail
export JAVA_HOME="${JAVA_HOME_17_X64:?JDK 17 required}"
export ANDROID_HOME="${ANDROID_HOME:?Android SDK required}"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$PATH"

src="$PWD/Ad Astra game"
out="$PWD/build"
temp="$(mktemp -d "${RUNNER_TEMP:?}/ad-astra.XXXXXXXX")"
trap 'rm -rf -- "$temp"' EXIT
project="$temp/game"
export XDG_CONFIG_HOME="$temp/config"
export XDG_CACHE_HOME="$temp/cache"
mkdir -p "$project" "$XDG_CONFIG_HOME/godot" "$XDG_CACHE_HOME" "$temp/web"

# Do not export the previous builds or the old import cache. The existing music,
# fonts, artwork, project autoloads and import metadata stay with this copy.
rsync -rt --exclude='/.godot/' --exclude='/android/' --exclude='/tests/' \
  --exclude='/index.*' --exclude='*.tmp' --exclude='*.exe' --exclude='*.pck' \
  --exclude='*.wasm' --exclude='*.apk*' --exclude='*.aab' --exclude='*.zip' \
  --exclude='*.keystore' --exclude='*.jks' --exclude='*.p12' \
  --exclude='export_credentials.cfg' --exclude='/addons/' "$src/" "$project/"
# A standalone preview must not inject the Yandex Games host SDK.
sed -i -e '/^YandexSDK=/d' -e '/^enabled=.*godot-yandex-games-sdk/d' "$project/project.godot"
sed -i \
  -e 's/^package\/unique_name=.*/package\/unique_name="com.example.adastra.preview111"/' \
  -e 's/^package\/name=.*/package\/name="Ad Astra 1.11 Preview"/' \
  -e 's/^gradle_build\/use_gradle_build=.*/gradle_build\/use_gradle_build=false/' \
  -e 's/^variant\/thread_support=.*/variant\/thread_support=false/' \
  -e '/^keystore\//d' "$project/export_presets.cfg"

# Use an ephemeral debug certificate for this job only. No release key is used.
keytool -genkeypair -noprompt -keystore "$temp/debug.keystore" -storetype JKS \
  -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 3650 \
  -storepass android -keypass android -dname "CN=Android Debug,O=Android,C=US"
cat > "$XDG_CONFIG_HOME/godot/editor_settings-4.3.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$JAVA_HOME"
export/android/debug_keystore = "$temp/debug.keystore"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
SETTINGS

godot --headless --path "$project" --import 2>&1 | tee "$temp/import.log"
if grep -F 'SCRIPT ERROR:' "$temp/import.log"; then exit 1; fi
cp -R "$src/tests" "$project/tests"
for test in flight_test flight_simulation career_test course_test navigation_test; do
  XDG_DATA_HOME="$temp/$test" timeout 90s godot --headless --path "$project" --fixed-fps 60 --script "res://tests/$test.gd" 2>&1 | tee "$temp/$test.log"
  if grep -F 'SCRIPT ERROR:' "$temp/$test.log"; then exit 1; fi
done
mkdir -p "$out/screens"
AD_ASTRA_SCREENSHOTS="$out/screens" LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME="$temp/captures" \
  timeout 120s xvfb-run -a -s '-screen 0 1280x1200x24' godot --audio-driver Dummy --path "$project" \
  --resolution 486x1080 --fixed-fps 30 --script res://tests/screenshots.gd 2>&1 | tee "$temp/screens.log"
test -s "$out/screens/09_Result.png"
if grep -E 'SCRIPT ERROR:|SHADER ERROR:' "$temp/screens.log"; then exit 1; fi
# For 1.11, compare with 1.1.0 in the same software-rendered window on this runner.
base=34cc8756f75e03bcd23f5ccf754c7d9b7ad53345
if git cat-file -e "$base^{commit}" 2>/dev/null; then
  old="$temp/v110"
  cp -a "$project" "$old"
  for file in project.godot space_race.gd flight_hud.gd spaceship.gd spaceship.tscn flight_course.gd flight_gate.gd flight_sky.gd events.gd career.gd; do
    git show "$base:Ad Astra game/$file" > "$old/$file"
  done
  sed -i -e '/^YandexSDK=/d' -e '/^enabled=.*godot-yandex-games-sdk/d' "$old/project.godot"
  for dir in "$old" "$project"; do
    LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME="$temp/bench-$(basename "$dir")" \
      timeout 120s xvfb-run -a -s '-screen 0 1280x1200x24' godot --audio-driver Dummy --path "$dir" \
      --disable-vsync --resolution 360x800 --fixed-fps 60 --script res://tests/benchmark.gd
  done
fi
mv "$project/tests" "$temp/tests"
godot --headless --path "$project" --export-debug Android "$temp/preview.apk"
godot --headless --path "$project" --export-release Web "$temp/web/index.html"

# Reject an unsigned APK, a wrong application ID, stale content or a broken web export.
sdk_tools="$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
"$sdk_tools/apksigner" verify --verbose "$temp/preview.apk"
"$sdk_tools/aapt" dump badging "$temp/preview.apk" > "$temp/badging.txt"
grep -F "package: name='com.example.adastra.preview111' versionCode='9' versionName='1.11'" "$temp/badging.txt"
python3 - "$temp" <<'PY'
from pathlib import Path
import sys
import zipfile

root = Path(sys.argv[1])
with zipfile.ZipFile(root / 'preview.apk') as apk:
    if apk.testzip() is not None:
        raise SystemExit('APK CRC check failed')
    for item in ('AndroidManifest.xml', 'assets/project.binary', 'lib/arm64-v8a/libgodot_android.so'):
        if apk.getinfo(item).file_size == 0:
            raise SystemExit('Empty APK entry: ' + item)
web = root / 'web'
for name, magic in [('index.wasm', b'\x00asm'), ('index.pck', b'GDPC')]:
    with (web / name).open('rb') as binary:
        if binary.read(4) != magic:
            raise SystemExit('Invalid ' + name)
if 'index.js' not in (web / 'index.html').read_text() or not (web / 'index.js').stat().st_size:
    raise SystemExit('Missing Web loader')
PY
mkdir -p "$out/web"
install -m 0644 "$temp/preview.apk" "$out/Ad_Astra_1.11.apk"
cp -r "$temp/web/." "$out/web/"
