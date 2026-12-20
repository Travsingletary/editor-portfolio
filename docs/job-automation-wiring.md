# Job automation wiring (agentcookie + email)

This repo wires the **Daily LA Video Editor Job Hunt** automation prerequisites:

| Need | Path |
|------|------|
| Inbox scan | **Gmail MCP** (preferred) + **himalaya** CLI fallback |
| Logged-in Indeed/Chrome | **agentcookie** sink → Chrome CDP `:9222` |

Automation: https://cursor.com/automations/02a866c0-95d1-11f1-ba66-0e7d0216e441

## 1. Email (do this first — unblocks inbox scanning)

### A. Gmail MCP on the Automation (preferred)

1. Open [cursor.com/agents](https://cursor.com/agents) → MCP → enable/add **Gmail**.
2. Complete **cloud** OAuth Login there (desktop “Connected” is not enough for scheduled runs).
3. Open the automation → **Tools** → **MCP server** → attach **Gmail** → Save.
4. If a scheduled run still has no Gmail tools: remove Gmail from the automation, re-add, Save (known case-sensitivity glitch).

### B. Himalaya fallback (matches the automation prompt)

1. Create a Google [App Password](https://myaccount.google.com/apppasswords) for `trav.singletary@gmail.com` (2FA required).
2. In [Cloud Agents → Secrets](https://cursor.com/dashboard/cloud-agents) (or this environment’s Secrets), add:
   - `GMAIL_ADDRESS` = `trav.singletary@gmail.com` (optional)
   - `GMAIL_APP_PASSWORD` = the app password (**Runtime Secret**)
3. On next agent boot, `scripts/job-agent/start-job-agent-services.sh` writes `~/.config/himalaya/config.toml`.
4. Verify: `himalaya envelope list -s 1` or `bash scripts/job-agent/status.sh`

## 2. agentcookie (logged-in browser)

agentcookie continuously syncs Chrome cookies from your **Mac (source)** to this **Linux sink** over Tailscale, then injects them into Chrome via CDP.

Cursor managed VMs use **Tailscale userspace networking**. That often has **no bindable `100.x` interface**, so inbound cookie sync can fail. If `pair-agentcookie-sink.sh` or `status.sh` reports no Tailscale IP / inbound failure, run the sink on:

- a **My Machine** / always-on Linux box with full Tailscale, or
- keep searching logged-out and rely on ATS direct-apply (update the automation prompt’s hard stop if you choose this)

### Mac (source) — once

```bash
curl -LO https://github.com/mvanhorn/agentcookie/releases/download/v1.0.0/agentcookie_1.0.0_darwin_arm64.tar.gz
tar -xzf agentcookie_1.0.0_darwin_arm64.tar.gz
sudo mv agentcookie /usr/local/bin/

# Tailscale must be up on the Mac. Peer = this agent's Tailscale hostname.
agentcookie wizard install --as source --peer cursor-job-agent
# Keep this running; note pairing code + pair URL from ~/.agentcookie/pairing.json
```

### Cloud agent / Linux sink

1. Add Cloud Agents secret `TS_AUTHKEY` (Tailscale auth key, reusable recommended for agents).
2. Optional: `TS_HOSTNAME=cursor-job-agent`
3. Boot an agent so `install` + `start` run (installs agentcookie, himalaya, Tailscale; starts Chrome CDP + Tailscale).
4. Pair:

```bash
bash scripts/job-agent/pair-agentcookie-sink.sh \
  --peer YOUR_MAC_TAILSCALE_HOSTNAME \
  --code ABCD-EFGH-IJKL \
  --pair-url 'http://YOUR_MAC:9998/pair'
agentcookie sink   # or re-run start-job-agent-services.sh
bash scripts/job-agent/status.sh
```

5. On the Mac, open any site so cookies change; sink logs should show live CDP inject.

`start-job-agent-services.sh` launches Chrome with a dedicated profile and `--remote-debugging-port=9222` (required on Chrome 136+; the default profile ignores the debug port). Drive that Chrome window for Indeed — it is the session agentcookie injects into.

**Google/Indeed DBSC note:** Google account cookies are device-bound and may not copy. Sign the sink Chrome into Google once if needed. Indeed and most ATS cookies usually sync.

## 3. Attach tools on the Automation

On https://cursor.com/automations/02a866c0-95d1-11f1-ba66-0e7d0216e441 → Tools:

- Gmail MCP (required for cloud inbox without himalaya secrets)
- Computer use (already default) for Indeed/browser
- Keep repo = `editor-portfolio` so `.cursor/environment.json` install/start runs

## 4. Verify before trusting the schedule

```bash
bash scripts/job-agent/status.sh
```

Expect OK for: himalaya (or Gmail MCP in transcript), chrome_cdp, and — if using cookies — tailscale + agentcookie_sink_proc.

Then trigger a manual automation run and confirm the Daily Job Application Report.

## Scripts

| Script | Role |
|--------|------|
| `scripts/job-agent/install-deps.sh` | Install himalaya, agentcookie, Tailscale |
| `scripts/job-agent/start-job-agent-services.sh` | Boot himalaya config, Chrome CDP, Tailscale, sink |
| `scripts/job-agent/pair-agentcookie-sink.sh` | Pair Mac source ↔ Linux sink |
| `scripts/job-agent/status.sh` | Prove what is actually working |
