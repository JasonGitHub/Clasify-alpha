#!/bin/bash
# Films a start of the iPhone app in the Simulator with the iPhone in Dark Mode, and looks for a
# light frame (darkstart.py). Usage: darkstart.sh <device> <app id> <app path>
# Fake music only (-SimWalk: made-up names, drawn covers). The film stays in the runner's temp
# folder and is never uploaded: the log gets numbers. Only a red check saves two frames of it (the
# first light one, the first after the light part) in phone-walk/, which the job keeps (#1474).
# Then the moving-screen check (film_moves.swift, SimWalkMoves.swift): the next start with its covers
# on the phone, fast turns in Songs (also in Light), and Cover Flow open and closed.
set -euo pipefail
device=$1 app_id=$2 app=$3
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${RUNNER_TEMP:-/tmp}/darkstart.XXXXXX")

# Starts the recorder and waits for it: record <file> <name of the check>.
record() {
  xcrun simctl io "$device" recordVideo --codec=h264 --force "$1" > "$work/record.log" 2>&1 & recorder=$!
  # A busy runner can take longer than 10 s to start the recorder (CLA-453).
  SECONDS=0
  for _ in $(seq 300); do grep -q "Recording started" "$work/record.log" && break; sleep 0.2; done
  grep -q "Recording started" "$work/record.log" \
    || { echo "$2: no recording after $SECONDS s; the recorder said:"; cat "$work/record.log"; return 1; }
  echo "$2: the recording started after $SECONDS s"
}

film() {
  # macOS 15 names: AVAssetReader has newer ones in macOS 27. No Swift: see film_reader.h.
  SECONDS=0
  xcrun clang -fobjc-arc -O1 -Wall -Werror -target "$(uname -m)-apple-macosx15.0" -o "$work/film_tool" \
    "$here/film_reader.m" "$here/film_tool.m" -framework AVFoundation -framework CoreMedia \
    -framework CoreVideo -framework CoreGraphics -framework ImageIO -framework Foundation
  echo "dark start: the film tool was built in $SECONDS s, load $(sysctl -n vm.loadavg)"
  xcrun simctl bootstatus "$device" -b  # the walk leaves it on; boots it when it is off
  xcrun simctl ui "$device" appearance dark
  # A new install: iOS keeps no launch picture of an earlier start.
  xcrun simctl uninstall "$device" "$app_id"
  xcrun simctl install "$device" "$app"
  # Settings (dark) is in front first, so no light wallpaper is in the film.
  xcrun simctl launch "$device" com.apple.Preferences
  sleep 5
  record "$work/film.mov" "dark start"
  sleep 1
  xcrun simctl launch --console-pty "$device" "$app_id" -SimWalk -setup.done true > "$work/log.txt" 2>&1 & launched=$!
  # The film ends 1 s after the main menu has its lists.
  for _ in $(seq 150); do grep -q "simwalk step main: ok" "$work/log.txt" && break; sleep 0.2; done
  sleep 1
  kill -INT "$recorder"
  wait "$recorder" || true
  xcrun simctl terminate "$device" "$app_id" || true
  wait "$launched" || true
  grep -q "simwalk step main: ok" "$work/log.txt" || { echo "the app did not reach the main menu"; return 1; }
  "$work/film_tool" frames "$work/film.mov" > "$work/frames.bin" && return 0
  # A film that cannot be read says nothing about the app. Is it the file or the reading (#1552)?
  echo "dark start: the film could not be read; the recorder said:"; cat "$work/record.log"
  sleep 5
  "$work/film_tool" frames "$work/film.mov" > "$work/frames.bin" && echo "dark start: the second read is whole"
}

moves() {
  SECONDS=0
  xcrun clang -fobjc-arc -O1 -Wall -Werror -target "$(uname -m)-apple-macosx15.0" -c -o "$work/film_reader.o" "$here/film_reader.m"
  xcrun swiftc -O -wmo -target "$(uname -m)-apple-macosx15.0" -import-objc-header "$here/film_reader.h" -o "$work/film_moves" \
    "$here/moves_check.swift" "$here/moves_test.swift" "$here/film_moves.swift" "$work/film_reader.o" \
    -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework CoreGraphics -framework ImageIO \
    -framework Foundation -framework CoreFoundation  # film_reader.m needs them; no Swift file imports them
  echo "moving screen: the check was built in $SECONDS s, load $(sysctl -n vm.loadavg)"
  "$work/film_moves" --test
  # A motion check with Reduce Motion on proves nothing. The app's own answer is in its log below.
  motion=$(xcrun simctl spawn "$device" defaults read com.apple.Accessibility ReduceMotionEnabled 2>/dev/null || echo "not set")
  echo "Simulator Reduce Motion setting: $motion"
  if [ "$motion" = 1 ]; then
    xcrun simctl spawn "$device" defaults write com.apple.Accessibility ReduceMotionEnabled -bool false
    echo "Simulator Reduce Motion setting: set to off"
  fi
  moves_launch seed
  moves_wait seed 90
  xcrun simctl terminate "$device" "$app_id" || true
  wait "$launched" || true
  record "$work/moves.mov" "moving screen"
  moves_launch run
  ended=0; moves_wait run 180 || ended=1
  kill -INT "$recorder"
  wait "$recorder" || true
  xcrun simctl terminate "$device" "$app_id" || true
  wait "$launched" || true
  [ $ended -eq 0 ]
  grep -q "simwalk reduce motion: off" "$work/moves-run.txt" || { echo "the app runs with Reduce Motion on"; return 1; }
  if grep "simwalk step .*: fail" "$work/moves-seed.txt" "$work/moves-run.txt"; then return 1; fi
}
moves_launch() {
  xcrun simctl launch --console-pty "$device" "$app_id" -SimWalk -SimWalkMoves "$1" -setup.done true > "$work/moves-$1.txt" 2>&1 & launched=$!
}
moves_wait() {
  for _ in $(seq $(($2 * 5))); do grep -q "simwalk moves $1: done" "$work/moves-$1.txt" && break; sleep 0.2; done
  tr -d '\r' < "$work/moves-$1.txt" | grep -E "simwalk (step|moves|reduce)|main menu covers|art:" || true
  grep -q "simwalk moves $1: done" "$work/moves-$1.txt" || { echo "the $1 walk did not end in $2 s"; return 1; }
}

# A subshell with its own -e: a failed command ends the film, and darkstart.py then gets no
# frames and decides (GATE).
set +e
( set -e; film )
[ $? -eq 0 ] || : > "$work/frames.bin"
GATE=report  # prints and never fails; "gate" after about 20 runs with no false red (the count is in #1517)
( set -e; moves ); moving=$?
[ $moving -eq 0 ] || echo "moving screen: RED, the walk or its film failed"
if [ -s "$work/moves.mov" ] && [ -x "$work/film_moves" ]; then
  moved() { sed -nE "s/.*simwalk moves $1: .*, ([0-9]+) changed the list.*/\1/p" "$work/moves-run.txt" | awk '{ n += $1 } END { print n + 0 }'; }
  "$work/film_moves" "$work/moves.mov" "$GATE" "$(moved turn)" "$(moved turnLight)" "$work/moves-save.txt" || moving=1
fi
[ "$GATE" = gate ] || moving=0
xcrun simctl ui "$device" appearance light
xcrun simctl shutdown "$device"
# #1474: the covers that the main menu took, as places in the walk's drawn library (no names, no IDs).
[ -f "$work/log.txt" ] && tr -d '\r' < "$work/log.txt" | sed -n 's/.*\(main art: set .*\)/dark start: \1/p'
python3 "$here/darkstart.py" "$work/save.txt" < "$work/frames.bin"
status=$?
# One frame is saved in each run, so a fault in it shows before a red check needs it. It never changes the result.
echo "0 first" | "$work/film_tool" save "$work/film.mov" "$work" && [ -s "$work/first.png" ] \
  || echo "dark start: film_tool could not save a frame"
if [ -s "$work/save.txt" ]; then
  mkdir -p phone-walk
  "$work/film_tool" save "$work/film.mov" phone-walk < "$work/save.txt" || echo "dark start: the frames were not saved"
fi
if grep -q moving "$work/moves-save.txt" 2>/dev/null; then
  mkdir -p phone-walk
  "$work/film_tool" save "$work/moves.mov" phone-walk < "$work/moves-save.txt" || echo "moving screen: the frames were not saved"
fi
[ $status -eq 0 ] && [ $moving -eq 0 ]
