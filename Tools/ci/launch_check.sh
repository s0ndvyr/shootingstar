#!/bin/bash
# Launch qualification on the simulator: a Release build, first install, no demo data, and the main thread as small as an iPhone's.
# usage: launch_check.sh <simulator name> <derived data> <result directory>
# This narrows the gap to a real iPhone. It does not replace opening the app on one.
set -uo pipefail
SIM=$1; DD=$2; OUT=$3; ID=app.shootingstar.music; FAILED=0; mkdir -p "$OUT"
APP="$DD/Build/Products/Release-iphonesimulator/ShootingStar.app"
echo "Main thread stack in the binary: $(otool -l "$APP/ShootingStar" | awk '/stacksize/ {print $2}') bytes (0 means the system's default)"
data() { xcrun simctl get_app_container "$SIM" $ID data; }
run() {
  echo "== $1"
  xcodebuild test-without-building -project App/ShootingStar.xcodeproj -scheme LaunchCheck -destination "platform=iOS Simulator,name=$SIM" -only-testing:"ShootingStarUITests/LaunchTests/$1" \
    CODE_SIGNING_ALLOWED=NO -derivedDataPath "$DD" -resultBundlePath "$OUT/$1.xcresult" | grep -E "error:|NOTE |Test Case.*(passed|failed)|Terminating" | sed "s#$PWD/##" | head -20 || FAILED=1
}
xcrun simctl uninstall "$SIM" $ID 2>/dev/null
run test1FreshInstallOpensAndStaysOpen
run test2KeepsWhatWasMadeAndReopens
# Songs arrive as they would after a damaged database: audio on disk, found and added again at launch.
D=$(data) && python3 - "$D/Library/Application Support/ShootingStar" <<'P'
import glob, math, os, struct, sys, wave
root = sys.argv[1]; os.makedirs(root + "/Media", exist_ok=True)
for i in range(3):
    with wave.open(f"{root}/Media/Launch Tone {i}.wav", "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(44100)
        w.writeframes(b"".join(struct.pack("<hh", *(2 * [int(6000 * math.sin(2 * math.pi * 220 * (i + 1) * n / 44100))])) for n in range(44100 * 40)))
for f in glob.glob(root + "/Library/Library.sqlite*"): os.remove(f)
open(root + "/Library/Library.sqlite", "wb").write(b"damaged" * 1000)
P
run test3OpensWithSongsAndPlays
echo "== Startup log"; D=$(data) && cp "$D/Documents/Startup Log.txt" "$OUT/startup-log.txt" && cat "$OUT/startup-log.txt"
for r in "$OUT"/*.xcresult; do grep -q . <(xcrun xcresulttool get test-results summary --path "$r" 2>/dev/null | grep -E '"result" : "Passed"') || FAILED=1; done
exit $FAILED
