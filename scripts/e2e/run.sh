#!/bin/bash
# One phase of the paid-flow e2e test (app-e2e.yml): starts the e2e build of myPod with the
# phase's launch arguments, captures myPod's window at each `SHOT` line the app writes, and
# fails unless the app ends with `RESULT pass`. Arguments: phase, server host, paid (yes/no),
# output folder. Needs $APP.
set -u
phase=$1 host=$2 paid=$3 out=$4
mkdir -p "$out/shots"
log="$out/$phase-app.txt"
: > "$log"
"$APP/Contents/MacOS/myPod" -e2e.phase "$phase" -e2e.host "$host" -e2e.paid "$paid" \
  -e2e.feed "http://127.0.0.1:8787/launch/latest.json" > "$log" 2> "$out/$phase-stderr.txt" &
pid=$!
seen=0
end=$((SECONDS + 480))
capture() {  # $1 = line number in the SHOT list
  local line name window file
  line=$(grep "E2ETest-paid-flow SHOT" "$log" | sed -n "$1p")
  name=$(echo "$line" | awk '{print $3}')
  window=$(echo "$line" | awk '{print $4}')
  file="$out/shots/$phase-$name.png"
  if [ "$window" != 0 ] && screencapture -x -o -l"$window" "$file" 2> /dev/null && [ -s "$file" ]; then :
  else screencapture -x "$file" || true; fi
  if [ -s "$file" ]; then echo "shot $phase-$name (window $window)"
  else echo "::error::$phase: no capture for $name"; missing=$((missing + 1)); fi
}
missing=0
while kill -0 "$pid" 2> /dev/null && [ $SECONDS -lt $end ]; do
  count=$(grep -c "E2ETest-paid-flow SHOT" "$log" || true)
  while [ "$seen" -lt "$count" ]; do seen=$((seen + 1)); capture "$seen"; done
  sleep 0.2
done
if kill -0 "$pid" 2> /dev/null; then
  echo "::error::$phase: myPod did not end within 480 s"
  screencapture -x "$out/shots/$phase-timeout.png"
  kill "$pid"; sleep 2; kill -9 "$pid" 2> /dev/null || true
fi
wait "$pid"; code=$?
echo "---- $phase: app log"; cat "$log"
echo "---- $phase: stderr (last 40 lines)"; tail -n 40 "$out/$phase-stderr.txt"
if grep -q "E2ETest-paid-flow RESULT pass" "$log" && [ "$code" = 0 ] && [ "$missing" = 0 ]; then echo "$phase: pass"; exit 0; fi
echo "::error::$phase: fail (exit $code, $missing captures missing): $(grep 'E2ETest-paid-flow FAIL' "$log" | cut -d' ' -f3- | tr '\n' ';')"
exit 1
