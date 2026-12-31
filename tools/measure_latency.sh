#!/bin/sh
# Measures update latency (NFR03) on a device or simulator with the LOCAL
# emulators, and saves every sample.
#   tools/measure_latency.sh <device id> [name of the result]
set -e
cd "$(dirname "$0")/.."
device=${1:?Give a device id from: flutter devices}
out=test_evidence/latency/${2:-ios_simulator_local}
log=$(mktemp)
mkdir -p test_evidence/latency

tools/start_emulators.sh > "$log.emulators" 2>&1 &
emulators=$!
trap 'pkill -INT -P $emulators; wait $emulators' EXIT
tries=0
until grep -q "All emulators ready" "$log.emulators"; do
  tries=$((tries + 1))
  [ $tries -lt 90 ] || { echo "The emulators did not start:"; tail "$log.emulators"; exit 1; }
  sleep 1
done

flutter test integration_test/latency_test.dart -d "$device" \
  --dart-define=USE_EMULATORS=true > "$log" 2>&1 || { tail -40 "$log"; exit 1; }

{
  echo "event,sample,screen_ms,server_answer_ms"
  sed -n 's/.*LATENCY://p' "$log"
} > "$out.csv"
{
  echo "event,samples,min_ms,median_ms,p95_ms,max_ms,median_server_answer_ms,warm_up_ms"
  sed -n 's/.*SUMMARY://p' "$log"
} > "${out}_summary.csv"
cat "${out}_summary.csv"
