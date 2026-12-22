# Local LiveKit settings. Source this from the project root.
#
# functions/.secret.local holds the LiveKit address and keys for the emulators.
# It is created here with a random secret that only works on this Mac. To use a
# LiveKit Cloud test project instead, put its three values in that file.
# Never commit it.
secrets_file=functions/.secret.local
if [ ! -f "$secrets_file" ]; then
  (umask 077; cat > "$secrets_file" <<EOF
LIVEKIT_API_KEY=localdev
LIVEKIT_API_SECRET=$(openssl rand -hex 32)
LIVEKIT_WS_URL=ws://127.0.0.1:7880
EOF
  )
fi

uses_local_livekit() {
  grep -q '^LIVEKIT_WS_URL=ws://127.0.0.1:7880$' "$secrets_file"
}

write_livekit_config() {
  (umask 077; cat > livekit.local.yaml <<EOF
port: 7880
bind_addresses: ["127.0.0.1"]
rtc:
  tcp_port: 7881
  udp_port: 7882
  node_ip: 127.0.0.1
  use_external_ip: false
  enable_loopback_candidate: true
  interfaces: { includes: ["lo0"] }
room:
  # Only getVideoToken creates rooms, so an old token cannot reopen one.
  auto_create: false
keys:
  $(sed -n 's/^LIVEKIT_API_KEY=//p' "$secrets_file"): $(sed -n 's/^LIVEKIT_API_SECRET=//p' "$secrets_file")
EOF
  )
}
