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

# TEST ONLY: where the time of the first swiftc goes. Real, user and system time, and the page-ins.
busy() {
  echo "timing: $(date +%T) load $(sysctl -n vm.loadavg)"
  ps -Ao %cpu,time,comm -r | awk 'NR < 8 { n = split($3, p, "/"); print "timing:   " $1 " % " $2 " " p[n] }'
}
timed() {
  local name=$1; shift
  /usr/bin/time -l "$@" > "$work/timed.log" 2>&1 || { cat "$work/timed.log"; return 1; }
  echo "timing: $name:$(sed -nE '/ real .* user .* sys/p; s/^ *([0-9]+)  (page reclaims|page faults)$/, \1 \2/p' "$work/timed.log" | tr -d '\n')"
}
probe() {
  local t="-target $(uname -m)-apple-macosx15.0"
  busy
  timed "xcrun --find swiftc" xcrun --find swiftc
  timed "swiftc --version" xcrun swiftc --version
  echo 'print(1)' > "$work/one.swift"
  timed "one line" xcrun swiftc $t -o "$work/one" "$work/one.swift"
  for m in Foundation CoreMedia AVFoundation; do
    printf 'import %s\nprint(1)\n' $m > "$work/two.swift"
    timed "import $m, first" xcrun swiftc $t -o "$work/two" "$work/two.swift"
    timed "import $m, again" xcrun swiftc $t -o "$work/two" "$work/two.swift"
  done
  busy
  timed "film_frames" xcrun swiftc $t -o "$work/film_frames" "$here/film_frames.swift"
}

film() {
  # macOS 15 names: AVAssetReader has newer ones in macOS 27.
  xcrun swiftc -target "$(uname -m)-apple-macosx15.0" -o "$work/film_frames" "$here/film_frames.swift"
  xcrun simctl bootstatus "$device" -b  # the walk leaves it on; boots it when it is off
  echo "timing: $(date +%T) xcrun simctl ui device appearance dark"
  xcrun simctl ui "$device" appearance dark
  # A new install: iOS keeps no launch picture of an earlier start.
  xcrun simctl uninstall "$device" "$app_id"
  xcrun simctl install "$device" "$app"
  # Settings (dark) is in front first, so no light wallpaper is in the film.
  xcrun simctl launch "$device" com.apple.Preferences
  sleep 5
  xcrun simctl io "$device" recordVideo --codec=h264 --force "$work/film.mov" > "$work/record.log" 2>&1 & recorder=$!
  for _ in $(seq 50); do grep -q "Recording started" "$work/record.log" && break; sleep 0.2; done
  grep -q "Recording started" "$work/record.log" || { cat "$work/record.log"; return 1; }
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
  "$work/film_frames" "$work/film.mov" > "$work/frames.bin"
}

moves() {
  timed "moves_test" xcrun swiftc -O -target "$(uname -m)-apple-macosx15.0" -o "$work/moves_test" "$here/moves_check.swift" "$here/moves_test.swift"
  "$work/moves_test"
  timed "film_moves" xcrun swiftc -O -target "$(uname -m)-apple-macosx15.0" -o "$work/film_moves" "$here/moves_check.swift" "$here/film_moves.swift"
  # A motion check with Reduce Motion on proves nothing. The app's own answer is in its log below.
  motion=$(xcrun simctl spawn "$device" defaults read com.apple.Accessibility ReduceMotionEnabled 2>/dev/null || echo "not set")
  echo "Simulator Reduce Motion setting: $motion"
  if [ "$motion" = 1 ]; then
    xcrun simctl spawn "$device" defaults write com.apple.Accessibility ReduceMotionEnabled -bool false
    echo "Simulator Reduce Motion setting: set to off"
  fi
  echo "timing: $(date +%T) moves_launch seed"
  moves_launch seed
  moves_wait seed 90
  xcrun simctl terminate "$device" "$app_id" || true
  wait "$launched" || true
  xcrun simctl io "$device" recordVideo --codec=h264 --force "$work/moves.mov" > "$work/record.log" 2>&1 & recorder=$!
  for _ in $(seq 50); do grep -q "Recording started" "$work/record.log" && break; sleep 0.2; done
  grep -q "Recording started" "$work/record.log" || { cat "$work/record.log"; return 1; }
  echo "timing: $(date +%T) moves_launch run"
  moves_launch run
  ended=0; moves_wait run 180 || ended=1
  echo "timing: $(date +%T) kill -INT recorder"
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

probe || echo "timing: a probe failed"
# A subshell with its own -e: a failed command ends the film, and darkstart.py then gets no
# frames and decides (GATE).
set +e
( set -e; film )
[ $? -eq 0 ] || : > "$work/frames.bin"
GATE=gate  # "report" prints and never fails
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
# Built in each run, so an error in it shows before a red check needs it. It never changes the result.
timed "save_frames" xcrun swiftc -target "$(uname -m)-apple-macosx15.0" -o "$work/save_frames" "$here/save_frames.swift" \
  || echo "dark start: save_frames did not build"
if [ -s "$work/save.txt" ]; then
  mkdir -p phone-walk
  "$work/save_frames" "$work/film.mov" phone-walk < "$work/save.txt" || echo "dark start: the frames were not saved"
fi
if grep -q moving "$work/moves-save.txt" 2>/dev/null; then
  mkdir -p phone-walk
  "$work/save_frames" "$work/moves.mov" phone-walk < "$work/moves-save.txt" || echo "moving screen: the frames were not saved"
fi
[ $status -eq 0 ] && [ $moving -eq 0 ]
