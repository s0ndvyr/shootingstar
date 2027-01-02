#!/bin/bash
# Shows what the main thread of a running app is busy with while it does one thing over and over.
# usage: profile.sh <simulator> <app> <output directory> <activity>...
set -uo pipefail
SIM=$1; APP=$2; OUT=$3; shift 3; ID=app.shootingstar.music; mkdir -p "$OUT"; xcrun simctl install "$SIM" "$APP"
for WHAT in "$@"; do
  xcrun simctl terminate "$SIM" $ID 2>/dev/null; D=$(xcrun simctl get_app_container "$SIM" $ID data)
  P=$(xcrun simctl launch "$SIM" $ID -demo -many 400 -playing 1 -world spatialGlass -repeat "$WHAT" | awk '{print $NF}')
  for _ in $(seq 1 60); do tail -20 "$D/Documents/Startup Log.txt" | grep -q "repeat: $WHAT" && break; sleep 2; done; sleep 4
  sudo sample "$P" 40 4 -mayDie -file "$OUT/$WHAT.txt" > /dev/null 2>&1; echo "$WHAT: $(grep -c . "$OUT/$WHAT.txt") lines"
done
sudo chown -R "$(whoami)" "$OUT"
