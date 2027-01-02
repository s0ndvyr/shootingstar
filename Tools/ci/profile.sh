#!/bin/bash
# Shows what the main thread of a running app is busy with. usage: profile.sh <simulator> <app> <output directory>
set -uo pipefail
SIM=$1; OUT=$3; ID=app.shootingstar.music; mkdir -p "$OUT"
xcrun simctl terminate "$SIM" $ID 2>/dev/null; xcrun simctl install "$SIM" "$2"; D=$(xcrun simctl get_app_container "$SIM" $ID data); rm -f "$D"/Documents/Smoothness.*
P=$(xcrun simctl launch "$SIM" $ID -demo -many 400 -playing 1 -world spatialGlass -measure 1 | awk '{print $NF}'); echo "Process $P"
for _ in $(seq 1 90); do [ -s "$D/Documents/Smoothness.json" ] && break; sleep 1; done
for i in $(seq 1 24); do
  N=$(python3 -c "import json;p=json.load(open('$D/Documents/Smoothness.json'))['phases'];print(len(p), p[-1]['name'])" 2>&1 | tail -1)
  sudo sample "$P" 6 3 -mayDie -file "$OUT/$i.txt" > "$OUT/sample.log" 2>&1 || tail -2 "$OUT/sample.log"
  echo "$i: after step $N"; [ -s "$D/Documents/Smoothness.done" ] && break
done
sudo chown -R "$(whoami)" "$OUT"; ls -la "$OUT" | head -5; cp "$D/Documents/Smoothness.json" "$OUT/" 
