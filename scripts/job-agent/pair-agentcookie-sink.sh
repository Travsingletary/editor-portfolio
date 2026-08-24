#!/usr/bin/env bash
# Pair this Linux cloud agent as an agentcookie sink against your Mac source.
# Prerequisites:
#   1. Mac: agentcookie wizard install --as source --peer <this-hostname>
#   2. This VM: Tailscale up (TS_AUTHKEY), Chrome CDP listening
#   3. Pass pairing code + pair URL from the Mac wizard
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  pair-agentcookie-sink.sh --peer MAC_TAILSCALE_HOSTNAME --code PAIR_CODE --pair-url PAIR_URL

Example:
  pair-agentcookie-sink.sh \
    --peer traviss-macbook-pro \
    --code ABCD-EFGH-IJKL \
    --pair-url http://traviss-macbook-pro.tailnet-XXXX.ts.net:9998/pair
EOF
}

PEER=""
CODE=""
PAIR_URL=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --peer) PEER="$2"; shift 2 ;;
    --code) CODE="$2"; shift 2 ;;
    --pair-url) PAIR_URL="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown arg: $1"; usage; exit 2 ;;
  esac
done

[[ -n "${PEER}" && -n "${CODE}" && -n "${PAIR_URL}" ]] || { usage; exit 2; }
command -v agentcookie >/dev/null || { echo "agentcookie missing — run install-deps.sh"; exit 1; }
command -v tailscale >/dev/null || { echo "tailscale missing"; exit 1; }

TS_IP="$(tailscale ip -4 2>/dev/null || true)"
if [[ -z "${TS_IP}" ]]; then
  echo "ERROR: no Tailscale IPv4. Managed cloud agents use userspace Tailscale;"
  echo "if inbound cookie sync fails, run the sink on a My Machine / always-on Linux box with full Tailscale instead."
  exit 1
fi

CDP_PORT=9222
for port in 9222 9223 9224 9228 9229 9400; do
  if curl -fsS -m 1 "http://127.0.0.1:${port}/json/version" >/dev/null 2>&1; then
    CDP_PORT="${port}"
    break
  fi
done

mkdir -p "${HOME}/.config/agentcookie"
cat >"${HOME}/.config/agentcookie/sink.yaml" <<EOF
listen:
  addr: ${TS_IP}:9999

peer:
  hostname: ${PEER}

live_cdp:
  enabled: true
  endpoint: http://127.0.0.1:${CDP_PORT}

skip_chrome_sqlite: true
EOF

cat >"${HOME}/.config/agentcookie/blocklist.yaml" <<'EOF'
version: 1
policy: blocklist
domains: []
EOF

echo "Wrote sink.yaml (listen ${TS_IP}:9999, CDP ${CDP_PORT}, peer ${PEER})"
agentcookie pair --as sink \
  --peer "${PEER}" \
  --code "${CODE}" \
  --pair-url "${PAIR_URL}"

echo "Pairing complete. Start sink with: agentcookie sink"
echo "Or re-run scripts/job-agent/start-job-agent-services.sh"
