#!/usr/bin/env bash
# Build the standalone Apache-2.0 AOSP signer from pinned sources using the standard JDK providers.
set -euo pipefail
export LC_ALL=C
here="$(cd "$(dirname "$0")" && pwd)"
out="$PWD/portable"
mkdir -p "$out"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
git init -q
git remote add origin https://android.googlesource.com/platform/tools/apksig
rev=5bd2e81b765cd0da6f0b6378d78b19abff04fe26
for retry in 1 2 3; do
  git -c http.version=HTTP/1.1 fetch -q --depth=1 origin refs/tags/android-15.0.0_r1 && break
  sleep 3
done
test "$(git rev-parse 'FETCH_HEAD^{commit}')" = "$rev"
git checkout -q "$rev" -- src/main/java src/apksigner/java LICENSE
mkdir classes
# Omit native platform Conscrypt integration and external cloud KMS adapters.
cli=src/apksigner/java/com/android/apksigner/ApkSignerTool.java
sed -i '1i// Offline build: omit platform-only Conscrypt setup. Use standard JDK providers.' "$cli"
sed -i '/\/\/ BEGIN-AOSP/,/\/\/ END-AOSP/d' "$cli"
find src/main/java src/apksigner/java -name '*.java' ! -path '*/kms/aws/*' ! -path '*/kms/gcp/*' | sort > sources.txt
javac -encoding UTF-8 --release 11 -d classes @sources.txt "$here/ReleaseCheck.java"
(cd src/apksigner/java && find . -type f ! -name '*.java' -exec cp --parents {} "$tmp/classes/" \;)
cp LICENSE "$out/LICENSE-apksig.txt"
echo "Android Open Source Project - apksig, Apache License 2.0. Source: https://android.googlesource.com/platform/tools/apksig/+/$rev" > "$out/NOTICE.txt"
echo 'Offline build: ApkSignerTool.java omits platform-only Conscrypt integration. Cloud KMS adapters are not included. ReleaseCheck is a separate Ad Astra utility.' >> "$out/NOTICE.txt"
jar --create --date=2025-01-01T00:00:00Z --file="$out/apksigner.jar" --main-class=com.android.apksigner.ApkSignerTool -C classes . -C "$out" LICENSE-apksig.txt -C "$out" NOTICE.txt
java -jar "$out/apksigner.jar" version
hash="$(sha256sum "$out/apksigner.jar" | cut -d' ' -f1)"
echo "apksigner.jar $hash"
sed "s/@JAR_SHA256@/$hash/g" "$here/sign_offline.ps1" > "$out/sign_offline.ps1"
cp "$here/SIGN_OFFLINE.cmd" "$out/"
