#!/bin/bash
# Runs every backend test on local emulators. Each file gets its own emulators
# and ports, so the files run side by side. Works while start_emulators.sh runs.
cd "$(dirname "$0")/.." || exit 1
export JAVA_HOME="$(/usr/libexec/java_home -v 25+)" # the emulators need Java 25+
export PATH="$JAVA_HOME/bin:$PATH"
npm --prefix functions run build || exit 1
source tools/livekit.sh
if ! uses_local_livekit || ! command -v livekit-server > /dev/null; then
  echo "The video tests need the local LiveKit server (see tools/livekit.sh)."
  exit 1
fi
write_livekit_config

logs="$(mktemp -d)"
# The config must sit beside firestore.rules and functions/.
trap 'rm -f .test-emulators-*.json' EXIT
pids=()
port=9600
for file in functions/test/*.test.mjs; do
  name="$(basename "$file" .test.mjs)"
  config=".test-emulators-$name.json"
  node -e '
    const config = JSON.parse(require("fs").readFileSync("firebase.json", "utf8"));
    let port = Number(process.argv[1]);
    const next = () => ({ port: port++ });
    config.emulators = {
      auth: next(), functions: next(), hub: next(), logging: next(),
      eventarc: next(), tasks: next(),
      firestore: { ...next(), websocketPort: port++ },
      ui: { enabled: false },
    };
    require("fs").writeFileSync(process.argv[2], JSON.stringify(config));
  ' "$port" "$config"
  if [ "$name" = model ]; then # needs no emulators
    node --test --test-reporter=tap "$file" > "$logs/$name.log" 2>&1 &
  else
    FUNCTIONS_PORT=$((port + 1)) firebase emulators:exec --config "$config" \
      --only auth,firestore,functions --project "demo-telequeue-$(echo "$name" | tr "[:upper:]" "[:lower:]")" \
      "node --test --test-reporter=tap $file" > "$logs/$name.log" 2>&1 &
  fi
  pids+=($!)
  port=$((port + 10))
done

status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
for log in "$logs"/*.log; do
  echo "== $(basename "$log" .log)"
  grep -E '^ *(not )?ok |^# (tests|pass|fail) ' "$log"
done
echo "Full logs: $logs"
[ $status = 0 ] && echo "ALL PASSED" || echo "FAILED"
exit $status
