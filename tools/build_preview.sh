#!/usr/bin/env bash
# Run from the checkout root after installing Godot 4.5.1 and its export templates.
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
  -e 's/^package\/unique_name=.*/package\/unique_name="com.example.adastra.preview112"/' \
  -e 's/^package\/name=.*/package\/name="Ad Astra 1.12 Preview"/' \
  -e 's/^gradle_build\/use_gradle_build=.*/gradle_build\/use_gradle_build=false/' \
  -e 's/^variant\/thread_support=.*/variant\/thread_support=false/' \
  -e '/^keystore\//d' "$project/export_presets.cfg"

# Use an ephemeral debug certificate for this job only. No release key is used.
keytool -genkeypair -noprompt -keystore "$temp/debug.keystore" -storetype JKS \
  -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 3650 \
  -storepass android -keypass android -dname "CN=Android Debug,O=Android,C=US"
cat > "$XDG_CONFIG_HOME/godot/editor_settings-4.5.tres" <<SETTINGS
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
for test in flight_test flight_simulation career_test course_test navigation_test balance_test; do
  XDG_DATA_HOME="$temp/$test" timeout 90s godot --headless --path "$project" --fixed-fps 60 --script "res://tests/$test.gd" 2>&1 | tee "$temp/$test.log"
  if grep -F 'SCRIPT ERROR:' "$temp/$test.log"; then exit 1; fi
done
mkdir -p "$out/screens"
AD_ASTRA_SCREENSHOTS="$out/screens" LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME="$temp/captures" \
  timeout 120s xvfb-run -a -s '-screen 0 1280x1800x24' godot --audio-driver Dummy --path "$project" \
  --resolution 720x1600 --fixed-fps 30 --script res://tests/screenshots.gd 2>&1 | tee "$temp/screens.log"
test -s "$out/screens/09_Result.png"
if grep -E 'SCRIPT ERROR:|SHADER ERROR:' "$temp/screens.log"; then exit 1; fi
# For 1.12, compare with 1.11 in the same software-rendered window on this runner.
base=4a533553ec92f1ea961020c4e673efecf51ec251
if git cat-file -e "$base^{commit}" 2>/dev/null; then
  old="$temp/v111"
  cp -a "$project" "$old"
  for file in project.godot main_menu.gd camera_2d.gd asteroid_1.gd space_race.tscn space_race.gd flight_hud.gd spaceship.gd spaceship.tscn flight_course.gd flight_gate.gd flight_sky.gd events.gd career.gd; do
    git show "$base:Ad Astra game/$file" > "$old/$file"
  done
  sed -i -e '/^YandexSDK=/d' -e '/^enabled=.*godot-yandex-games-sdk/d' "$old/project.godot"
  for dir in "$old" "$project"; do
    LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME="$temp/bench-$(basename "$dir")" \
      timeout 120s xvfb-run -a -s '-screen 0 1280x1800x24' godot --audio-driver Dummy --path "$dir" \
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
grep -F "package: name='com.example.adastra.preview112' versionCode='10' versionName='1.12'" "$temp/badging.txt"

# Release build. The original package ID is kept, and production keys stay offline.
cp "$src/export_presets.cfg" "$project/export_presets.cfg"
sed -i -e 's/^package\/signed=true/package\/signed=false/' -e '/^keystore\//d' "$project/export_presets.cfg"
godot --headless --path "$project" --export-release Android "$temp/unsigned.apk"
"$sdk_tools/aapt" dump badging "$temp/unsigned.apk" > "$temp/release.txt"
grep -F "package: name='com.example.adastra' versionCode='10' versionName='1.12'" "$temp/release.txt"
if grep -F 'application-debuggable' "$temp/release.txt"; then exit 1; fi
unzip -p "$temp/unsigned.apk" lib/arm64-v8a/libgodot_android.so > "$temp/libgodot.so"
readelf -W -l "$temp/libgodot.so" | grep ' LOAD '
"$sdk_tools/zipalign" -f -P 16 4 "$temp/unsigned.apk" "$temp/ready.apk"
"$sdk_tools/zipalign" -c -P 16 4 "$temp/ready.apk"
# Exercise the signing workflow on a disposable copy. It never leaves this runner.
"$sdk_tools/apksigner" sign --ks "$temp/debug.keystore" --ks-pass pass:android --key-pass pass:android \
  --ks-key-alias androiddebugkey --out "$temp/sign-check.apk" "$temp/ready.apk"
"$sdk_tools/apksigner" verify --verbose "$temp/sign-check.apk"
"$sdk_tools/zipalign" -c -P 16 4 "$temp/sign-check.apk"
mkdir -p "$out/rustore"
install -m 0644 "$temp/ready.apk" "$out/rustore/Ad_Astra_1.12_unsigned.apk"
cp tools/ANDROID.md tools/sign_android.ps1 "$src/ad_astra_icon.png" "$out/rustore/"

python3 - "$temp" <<'PY'
from pathlib import Path
import sys
import zipfile

root = Path(sys.argv[1])
for package in ('preview.apk', 'ready.apk'):
    with zipfile.ZipFile(root / package) as apk:
        if apk.testzip() is not None:
            raise SystemExit('APK CRC check failed')
        for item in ('AndroidManifest.xml', 'assets/project.binary', 'lib/arm64-v8a/libgodot_android.so',
                     'assets/spaceship.gdc', 'assets/flight_course.gdc', 'assets/trail_view.gdc',
                     'assets/flight_hud.gdc', 'assets/career.gdc', 'assets/flight_sky.gdc',
                     'assets/main_menu.tscn.remap', 'assets/settings.tscn.remap', 'assets/space_race.tscn.remap',
                     'assets/tutorial.tscn.remap', 'assets/ad_astra_icon.png.import'):
            if apk.getinfo(item).file_size == 0:
                raise SystemExit('Empty APK entry: ' + item)
        if any('/photo_' in n or n.startswith('assets/tests/') for n in apk.namelist()):
            raise SystemExit('Unexpected development assets')
        if sum(n.endswith('.mp3str') for n in apk.namelist()) != 4:
            raise SystemExit('Incomplete game soundtrack')
web = root / 'web'
for name, magic in [('index.wasm', b'\x00asm'), ('index.pck', b'GDPC')]:
    with (web / name).open('rb') as binary:
        if binary.read(4) != magic:
            raise SystemExit('Invalid ' + name)
if 'index.js' not in (web / 'index.html').read_text() or not (web / 'index.js').stat().st_size:
    raise SystemExit('Missing Web loader')
PY
mkdir -p "$out/web"
install -m 0644 "$temp/preview.apk" "$out/Ad_Astra_1.12.apk"
cp -r "$temp/web/." "$out/web/"

# The emulator can run the exact ARM64 package when native translation is enabled.
# Use the same release profile compiled for x86_64 on images without translation.
if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
  cp "$temp/sign-check.apk" "$RUNNER_TEMP/android-arm64.apk"
  sed -i -e 's|^architectures/arm64-v8a=true|architectures/arm64-v8a=false|' \
         -e 's|^architectures/x86_64=false|architectures/x86_64=true|' "$project/export_presets.cfg"
  godot --headless --path "$project" --export-release Android "$temp/x86.apk" > "$temp/x86.log" 2>&1 || { tail -30 "$temp/x86.log"; exit 1; }
  "$sdk_tools/zipalign" -f -P 16 4 "$temp/x86.apk" "$temp/x86-aligned.apk"
  "$sdk_tools/apksigner" sign --ks "$temp/debug.keystore" --ks-pass pass:android --key-pass pass:android \
    --ks-key-alias androiddebugkey --out "$RUNNER_TEMP/android-x86.apk" "$temp/x86-aligned.apk"
fi
