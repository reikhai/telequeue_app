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

# Set MAC_ADDRESS to the Mac's network address to let a real phone send and
# receive video too. tools/phone_proxy.mjs carries the rest of its traffic.
write_livekit_config() {
  local node_ip=127.0.0.1 interfaces='"lo0"'
  if [ -n "${MAC_ADDRESS:-}" ]; then
    local name
    name=$(ifconfig | awk -v ip="$MAC_ADDRESS" '/^[a-z]/ {n = $1} $1 == "inet" && $2 == ip {sub(":", "", n); print n}')
    if [ -z "$name" ]; then
      echo "MAC_ADDRESS=$MAC_ADDRESS is not an address of this Mac" >&2
      return 1
    fi
    node_ip=$MAC_ADDRESS
    interfaces="\"lo0\", \"$name\""
  fi
  (umask 077; cat > livekit.local.yaml <<EOF
port: 7880
bind_addresses: ["127.0.0.1"]
rtc:
  tcp_port: 7881
  udp_port: 7882
  node_ip: $node_ip
  use_external_ip: false
  enable_loopback_candidate: true
  interfaces: { includes: [$interfaces] }
room:
  # Only getVideoToken creates rooms, so an old token cannot reopen one.
  auto_create: false
keys:
  $(sed -n 's/^LIVEKIT_API_KEY=//p' "$secrets_file"): $(sed -n 's/^LIVEKIT_API_SECRET=//p' "$secrets_file")
EOF
  )
}
