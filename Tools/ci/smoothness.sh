#!/bin/bash
# Runs the app's own walk-through and saves what it measured, also when it has to be cut short.
# usage: smoothness.sh <simulator> <app> <output.json> <seconds> [sample output directory]
set -uo pipefail
SIM=$1; APP=$2; OUT=$3; LIMIT=$4; SAMPLE=${5:-}; ID=app.shootingstar.music
# Blur, glass and blending are not paid for by the app but by the programs that put the screen together.
screen() { ps -Ao time,comm | grep -E "backboardd|SimRenderServer|SimMetalHost|MTLSimDriverHost" | awk '{split($1,t,":"); n=0; for(i=1;i in t;i++) n=n*60+t[i]; s+=n} END {printf "%d", s}'; }
xcrun simctl terminate "$SIM" $ID 2>/dev/null; xcrun simctl uninstall "$SIM" $ID 2>/dev/null; xcrun simctl install "$SIM" "$APP"
D=$(xcrun simctl get_app_container "$SIM" $ID data); T=$SECONDS; S=$(screen)
xcrun simctl launch "$SIM" $ID -demo -many 400 -playing 1 -world spatialGlass -measure 1 > /dev/null
if [ -n "$SAMPLE" ]; then
  mkdir -p "$SAMPLE"; P=$(pgrep -f "ShootingStar.app/ShootingStar" | head -1)
  for _ in $(seq 1 60); do [ -s "$D/Documents/Smoothness.json" ] && break; sleep 2; done
  for i in $(seq 1 12); do sudo sample "$P" 8 2 -mayDie -file "$SAMPLE/$i.txt" > /dev/null 2>&1; [ $((SECONDS - T)) -gt "$LIMIT" ] && break; done
fi
while [ ! -s "$D/Documents/Smoothness.done" ] && [ $((SECONDS - T)) -lt "$LIMIT" ]; do sleep 3; done
echo "$(basename "$OUT"): $((SECONDS - T)) s, screen programs used $(($(screen) - S)) s of processor, finished: $([ -s "$D/Documents/Smoothness.done" ] && echo yes || echo no), load $(sysctl -n vm.loadavg)"
grep "measure:" "$D/Documents/Startup Log.txt"
cp "$D/Documents/Smoothness.json" "$OUT" || { echo "No result"; tail -5 "$D/Documents/Startup Log.txt"; xcrun simctl io "$SIM" screenshot "${OUT%.json}.png" > /dev/null 2>&1; exit 1; }
xcrun simctl terminate "$SIM" $ID 2>/dev/null; exit 0
