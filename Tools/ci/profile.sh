#!/bin/bash
# Times one activity with one kind of drawing left out at a time.
# usage: profile.sh <simulator> <app> <output directory> <activity:left,out>...
set -uo pipefail
SIM=$1; APP=$2; OUT=$3; shift 3; ID=app.shootingstar.music; mkdir -p "$OUT"; xcrun simctl install "$SIM" "$APP"
screen() { ps -Ao time,comm | grep -E "backboardd|SimRenderServer|SimMetalHost|MTLSimDriverHost" | awk '{split($1,t,":"); n=0; for(i=1;i in t;i++) n=n*60+t[i]; s+=n} END {printf "%d", s}'; }
for V in "$@"; do
  WHAT=${V%%:*}; OFF=${V#*:}; xcrun simctl terminate "$SIM" $ID 2>/dev/null; D=$(xcrun simctl get_app_container "$SIM" $ID data); L="$D/Documents/Startup Log.txt"
  N=$(grep -c "lab $WHAT" "$L" 2>/dev/null || true); S=$(screen)
  xcrun simctl launch "$SIM" $ID -demo -many 400 -playing 1 -world ${WORLD:-spatialGlass} -lab "$OFF" -repeat "$WHAT" > /dev/null
  for _ in $(seq 1 90); do [ "$(grep -c "lab $WHAT" "$L" 2>/dev/null || true)" -gt "${N:-0}" ] && break; sleep 1; done
  E=$(screen)
  echo "$(grep "lab $WHAT" "$L" | tail -1 | sed 's/^ *[0-9.]* *//')   screen programs $((E - S)) s" | tee -a "$OUT/lab.txt"
done
