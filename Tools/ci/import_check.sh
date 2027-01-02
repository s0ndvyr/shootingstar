#!/bin/bash
# Imports songs through the real Files picker into a release build.
# usage: import_check.sh <simulator name> <derived data> <result directory>
set -uo pipefail
SIM=$1; DD=$2; OUT=$3; ID=app.shootingstar.music; FAILED=0; mkdir -p "$OUT"
UDID=$(xcrun simctl list devices booted -j | python3 -c "import json,sys;print([d['udid'] for v in json.load(sys.stdin)['devices'].values() for d in v if d['name']=='$SIM'][0])")
# "On My iPhone" is a folder that belongs to the Files app, outside this app's reach until the picker grants it.
FILES=""
for _ in $(seq 1 30); do
  for M in ~/Library/Developer/CoreSimulator/Devices/$UDID/data/Containers/Shared/AppGroup/*/.com.apple.mobile_container_manager.metadata.plist; do
    [ "$(plutil -extract MCMMetadataIdentifier raw "$M" 2>/dev/null)" = group.com.apple.FileProvider.LocalStorage ] && FILES="$(dirname "$M")/File Provider Storage"
  done
  [ -n "$FILES" ] && break; sleep 3
done
echo "Files: $FILES"; mkdir -p "$FILES/Picker Folder/Inside"
python3 - "$FILES" <<'P'
import math, shutil, struct, sys, wave
d = sys.argv[1]; src = "App/ShootingStarTests/"
def tone(path, hz, seconds):
    with wave.open(path, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(44100)
        w.writeframes(b"".join(struct.pack("<hh", *(2 * [int(7000 * math.sin(2 * math.pi * hz * n / 44100))])) for n in range(44100 * seconds)))
tone(d + "/Picker One.wav", 220, 20); tone(d + "/Picker Two.wav", 330, 10)
tone(d + "/Picker Folder/Deep A.wav", 440, 5); tone(d + "/Picker Folder/Inside/Deep B.wav", 550, 5)
for a, b in [("a.mp3", "Picker mp3.mp3"), ("a.flac", "Picker flac.flac"), ("a.m4a", "Picker aac.m4a"), ("alac.m4a", "Picker alac.m4a"), ("a.caf", "Picker caf.caf"), ("raw.aac", "Picker raw.aac"), ("truncated.m4a", "Picker broken.m4a")]: shutil.copy(src + a, d + "/" + b)
P
ls -la "$FILES"
xcrun simctl uninstall "$UDID" $ID 2>/dev/null
# The Files service learns about files when it starts, not while they are put there behind its back.
xcrun simctl shutdown "$UDID"; xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
for i in $(seq 1 60); do L=$(sysctl -n vm.loadavg | awk '{print int($2)}'); [ "$L" -lt 8 ] && break; sleep 5; done; echo "Load is $L after $((i * 5)) s"
for T in ${4:-$(grep -oE "func test[0-9A-Za-z]+" App/ShootingStarUITests/ImportTests.swift | cut -c6-)}; do
  echo "== $T"
  xcodebuild test-without-building -project App/ShootingStar.xcodeproj -scheme LaunchCheck -destination "platform=iOS Simulator,id=$UDID" -only-testing:"ShootingStarUITests/ImportTests/$T" \
    CODE_SIGNING_ALLOWED=NO -derivedDataPath "$DD" -resultBundlePath "$OUT/$T.xcresult" > "$OUT/$T.log" 2>&1 || FAILED=1
  grep -E "error:|Test Case.*(passed|failed)|Terminating" "$OUT/$T.log" | sed "s#$PWD/##" | cut -c1-600 | head -20
  if [ $FAILED = 1 ]; then
    xcrun simctl spawn "$UDID" log show --last 5m --style compact --predicate 'eventMessage CONTAINS "Cannot get URL for item" OR eventMessage CONTAINS "empty array of items" OR eventMessage CONTAINS "Failed to copy the imported" OR (subsystem == "com.apple.DocumentManager" AND messageType == error)' 2>/dev/null | cut -c1-400 | tail -12
  fi
  grep "NOTE tapped" "$OUT/$T.log"
  sed -n '/NOTE screen/,$p' "$OUT/$T.log" | grep -E "NavigationBar|TabBar|Cell,|Alert|Sheet|(Button|StaticText), .*label" | grep -vE "label: '(Songs|Albums|Singles|Artists|Folders|Projects|Playlists|Collections|Smart|Favorites)" | cut -c1-170 | tail -60
  [ $FAILED = 1 ] && [ "$T" = test1OneSong ] && { echo "Nothing can be picked here, so the other tests would only repeat this."; break; }
done
D=$(xcrun simctl get_app_container "$UDID" $ID data)
echo "== Trace"; grep "files:" "$D/Documents/Startup Log.txt"
echo "== What is stored"; ls -la "$D/Library/Application Support/ShootingStar/Media"; ls -laR "$D/tmp" | head -30
exit $FAILED
