#!/bin/bash
# Packages an unsigned device build as an .ipa and checks what is inside.
# usage: package_ipa.sh <ShootingStar.app> <output directory>
set -euo pipefail
APP=$1; OUT=$2; mkdir -p "$OUT"
P="$APP/Info.plist"; get() { /usr/libexec/PlistBuddy -c "Print :$1" "$P"; }
VERSION=$(get CFBundleShortVersionString); BUILD=$(get CFBundleVersion); EXE=$(get CFBundleExecutable); SHA=${GITHUB_SHA:-$(git rev-parse HEAD)}
IPA="$OUT/ShootingStar-$VERSION-$BUILD-${SHA:0:7}-unsigned.ipa"

[ "$(get CFBundlePackageType)" = APPL ]; [ "$(get CFBundleIdentifier)" = app.shootingstar.music ]
[ "$(get CFBundleSupportedPlatforms:0)" = iPhoneOS ] || { echo "not a device build"; exit 1; }
lipo -archs "$APP/$EXE" | grep -qx arm64 || { echo "wrong architecture"; exit 1; }
get UIBackgroundModes | grep -q audio; get NSMicrophoneUsageDescription > /dev/null
[ "$(get CADisableMinimumFrameDurationOnPhone)" = true ] || { echo "animations would be held to 60 frames per second"; exit 1; }
# The code that takes songs from Files must be in this very binary.
for M in "files: picker answered" "files: picker closed WITHOUT an answer" "files: import begins"; do grep -qa "$M" "$APP/$EXE" || { echo "import code missing: $M"; exit 1; }; done
[ -d "$APP/StemSeparator.mlmodelc" ] || { echo "separation model missing"; exit 1; }
[ "$(ls "$APP" | grep -c '\.ttf$')" -ge 12 ] || { echo "typefaces missing"; exit 1; }
[ -f "$APP/Assets.car" ] || { echo "icon missing"; exit 1; }
if codesign -dv "$APP" 2>&1 | grep -q "Authority="; then echo "unexpectedly signed"; exit 1; fi

T=$(mktemp -d); mkdir "$T/Payload"; cp -R "$APP" "$T/Payload/"
(cd "$T" && zip -qry out.ipa Payload); mv "$T/out.ipa" "$IPA"
unzip -tq "$IPA"; unzip -l "$IPA" | grep -q "Payload/ShootingStar.app/$EXE$"

{
  echo "# Shooting Star $VERSION ($BUILD), unsigned"
  echo; echo "| | |"; echo "|---|---|"
  echo "| Commit | \`$SHA\` |"; echo "| Configuration | Release, iOS device, arm64 |"; echo "| Minimum system | iOS $(get MinimumOSVersion) |"
  echo "| Bundle identifier | \`$(get CFBundleIdentifier)\` |"; echo "| Built with | $(xcodebuild -version | tr '\n' ' ') |"
  echo "| File | $(basename "$IPA"), $(du -h "$IPA" | cut -f1) |"; echo "| SHA-256 | \`$(shasum -a 256 "$IPA" | cut -d' ' -f1)\` |"
  echo; echo "**This file is not signed and will not install as it is.** Sign it with your own Apple Developer identity and a provisioning profile for the bundle identifier (or one of your own). No special entitlements are needed."
} | tee "$OUT/REPORT.md" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
cat "$OUT/REPORT.md"
