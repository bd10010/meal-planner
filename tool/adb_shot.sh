#!/bin/bash
# Drives Meal Planner over adb and takes a screenshot, but only while it's the
# app in front: the phone is the owner's own (L-031).
#   bash tool/adb_shot.sh <name> ["device-side command"]   -> scratch/<name>.png
#   DEV=emulator-5554  another device (default: the phone)
#   W=4                seconds to wait before the screenshot (default 2)
# Example: W=3 bash tool/adb_shot.sh p1 "input tap 810 308; sleep 1; input tap 330 840"
export MSYS_NO_PATHCONV=1
A="$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"; D=${DEV:-R5GL40DL5CR}
front() {
  "$A" -s "$D" shell dumpsys activity activities 2>/dev/null |
    grep -m1 topResumedActivity | grep -q com.personal.meal_planner
}
front || { echo "NOT IN FRONT, stopped"; exit 1; }
[ -n "$2" ] && "$A" -s "$D" shell "$2"
sleep "${W:-2}"
front || { echo "NOT IN FRONT after, no screenshot"; exit 1; }
"$A" -s "$D" exec-out screencap -p > "scratch/$1.png" && echo "ok $1"
