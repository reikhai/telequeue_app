#!/bin/bash
# Runs Firebase and LiveKit locally: free, and never touches the live project.
# Data is cleared when the emulators stop.
set -e
cd "$(dirname "$0")/.."
export JAVA_HOME="$(/usr/libexec/java_home -v 25+)" # the emulators need Java 25+
export PATH="$JAVA_HOME/bin:$PATH"
npm --prefix functions run build

source tools/livekit.sh
if uses_local_livekit; then
  if command -v livekit-server > /dev/null; then
    write_livekit_config
    livekit-server --config livekit.local.yaml > livekit.log 2>&1 &
    trap "kill $! 2> /dev/null" EXIT
    echo "LiveKit: ws://127.0.0.1:7880 (log: livekit.log)"
  else
    echo "LiveKit is not installed, so video calls will not connect: brew install livekit"
  fi
fi
firebase emulators:start --only auth,firestore,functions,ui --project telequeue-644f8
