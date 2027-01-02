#!/bin/bash
# Runs the app's own walk-through and saves what it measured.
# usage: smoothness.sh <simulator> <app> <output.json> [world] [sample output directory]
set -uo pipefail
SIM=$1; APP=$2; OUT=$3; WORLD=${4:-spatialGlass}; SAMPLE=${5:-}; ID=app.shootingstar.music
xcrun simctl terminate "$SIM" $ID 2>/dev/null; xcrun simctl install "$SIM" "$APP"
D=$(xcrun simctl get_app_container "$SIM" $ID data); rm -f "$D/Documents/Smoothness.json"
xcrun simctl launch "$SIM" $ID -demo -many 400 -playing 1 -world "$WORLD" -measure 1
if [ -n "$SAMPLE" ]; then
  mkdir -p "$SAMPLE"; P=$(pgrep -f "ShootingStar.app/ShootingStar" | head -1)
  sleep 20; for i in 1 2 3 4 5 6 7 8; do sudo sample "$P" 8 2 -mayDie -file "$SAMPLE/$i.txt" > /dev/null 2>&1; done
fi
for _ in $(seq 1 140); do [ -s "$D/Documents/Smoothness.json" ] && break; sleep 3; done
cp "$D/Documents/Smoothness.json" "$OUT" || { echo "No result"; tail -5 "$D/Documents/Startup Log.txt"; exit 1; }
