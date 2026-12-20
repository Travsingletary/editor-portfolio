#!/usr/bin/env bash
# Report whether email + agentcookie prerequisites are actually usable.
set -euo pipefail

ok=0
warn=0
fail=0

check() {
  local level="$1" name="$2" detail="$3"
  printf '%-6s %-28s %s\n' "${level}" "${name}" "${detail}"
  case "${level}" in
    OK) ok=$((ok + 1)) ;;
    WARN) warn=$((warn + 1)) ;;
    FAIL) fail=$((fail + 1)) ;;
  esac
}

echo "=== job-agent status ==="

if command -v himalaya >/dev/null 2>&1; then
  check OK himalaya "$(himalaya --version 2>/dev/null | head -1)"
else
  check FAIL himalaya "not installed"
fi

if [[ -n "${GMAIL_APP_PASSWORD:-}" ]]; then
  check OK gmail_app_password "secret present"
elif [[ -f "${HOME}/.config/himalaya/config.toml" ]]; then
  check WARN gmail_app_password "config exists but GMAIL_APP_PASSWORD env unset this boot"
else
  check FAIL gmail_app_password "missing — set Cloud Agents secret GMAIL_APP_PASSWORD or auth Gmail MCP"
fi

if [[ -f "${HOME}/.config/himalaya/config.toml" ]]; then
  if himalaya account check >/dev/null 2>&1; then
    check OK himalaya_auth "account check passed"
  else
    check WARN himalaya_auth "config present but account check failed"
  fi
else
  check WARN himalaya_auth "no ~/.config/himalaya/config.toml"
fi

if command -v agentcookie >/dev/null 2>&1; then
  check OK agentcookie "v$(agentcookie version 2>/dev/null || echo '?')"
else
  check FAIL agentcookie "not installed"
fi

cdp_found=0
for port in 9222 9223 9224 9228 9229 9400; do
  if curl -fsS -m 1 "http://127.0.0.1:${port}/json/version" >/dev/null 2>&1; then
    check OK chrome_cdp "reachable on ${port}"
    cdp_found=1
    break
  fi
done
[[ "${cdp_found}" -eq 1 ]] || check FAIL chrome_cdp "no debug port listening"

if command -v tailscale >/dev/null 2>&1 && tailscale status >/dev/null 2>&1; then
  ts_ip="$(tailscale ip -4 2>/dev/null || true)"
  if [[ -n "${ts_ip}" ]]; then
    check OK tailscale "up (${ts_ip})"
  else
    check WARN tailscale "daemon up but no 100.x IP (userspace may block agentcookie inbound)"
  fi
else
  check FAIL tailscale "not up — set TS_AUTHKEY secret and reboot agent"
fi

if [[ -f "${HOME}/.config/agentcookie/sink.yaml" ]]; then
  check OK agentcookie_sink_cfg "sink.yaml present"
else
  check FAIL agentcookie_sink_cfg "missing — pair with Mac source first"
fi

if pgrep -f '[a]gentcookie sink' >/dev/null 2>&1; then
  check OK agentcookie_sink_proc "running"
else
  check WARN agentcookie_sink_proc "not running"
fi

echo "--- summary: ok=${ok} warn=${warn} fail=${fail} ---"
# Non-zero only when hard blockers remain for the automation's "required start".
if [[ "${fail}" -gt 0 ]]; then
  exit 1
fi
exit 0
