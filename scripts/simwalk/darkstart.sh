#!/bin/bash
# Check only, never to merge (CLA-444): locks the Simulator while a song plays, and takes pictures of
# the lock screen card, which the "myPod Lock" extension draws.
set -uo pipefail
device=$1 app_id=$2
mkdir -p phone-walk
open -a Simulator --args -CurrentDeviceUDID "$device"
sleep 10
xcrun simctl launch --console-pty "$device" "$app_id" -SimWalk > phone-walk/lock-log.txt 2>&1 &
for _ in $(seq 120); do grep -q "simwalk lock card: hold" phone-walk/lock-log.txt && break; sleep 0.5; done
xcrun simctl io "$device" screenshot phone-walk/lock-0-app.png
osascript -e 'tell application "Simulator" to activate' -e 'delay 2' \
  -e 'tell application "System Events" to keystroke "l" using command down' > phone-walk/lock-osascript.txt 2>&1
sleep 4
screencapture -x phone-walk/lock-mac.png || true
xcrun simctl io "$device" screenshot phone-walk/lock-1.png
# The lock turned the screen off: a second press of the side button wakes it on the lock screen.
osascript -e 'tell application "System Events" to keystroke "l" using command down' >> phone-walk/lock-osascript.txt 2>&1
sleep 3
xcrun simctl io "$device" screenshot phone-walk/lock-2.png
osascript -e 'tell application "System Events" to keystroke "h" using {command down, shift down}' >> phone-walk/lock-osascript.txt 2>&1
sleep 3
xcrun simctl io "$device" screenshot phone-walk/lock-3.png
cat phone-walk/lock-osascript.txt
grep -E "lock card|simwalk step" phone-walk/lock-log.txt | head -20
xcrun simctl terminate "$device" "$app_id" || true
