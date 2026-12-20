#!/usr/bin/env bash
# Idempotent install for Daily LA Video Editor Job Hunt tooling.
# Safe to run from .cursor/environment.json "install".
set -euo pipefail

# Prefer /usr/local when writable (or via sudo); otherwise ~/.local.
if [[ -n "${JOB_AGENT_PREFIX:-}" ]]; then
  PREFIX="${JOB_AGENT_PREFIX}"
elif [[ -w /usr/local/bin ]] || sudo -n true 2>/dev/null; then
  PREFIX="/usr/local"
else
  PREFIX="${HOME}/.local"
fi
BIN_DIR="${PREFIX}/bin"
mkdir -p "${BIN_DIR}" "${HOME}/.local/bin" "${HOME}/.config/himalaya" "${HOME}/.config/agentcookie"
export PATH="${BIN_DIR}:${HOME}/.local/bin:${PATH}"

have() { command -v "$1" >/dev/null 2>&1; }

install_bin() {
  local src="$1" dest="${BIN_DIR}/$(basename "$1")"
  if [[ -w "${BIN_DIR}" ]]; then
    install -m 0755 "${src}" "${dest}"
  else
    sudo install -m 0755 "${src}" "${dest}"
  fi
}

install_himalaya() {
  if have himalaya; then
    echo "[job-agent] himalaya already present: $(himalaya --version | head -1)"
    return 0
  fi
  echo "[job-agent] installing himalaya into ${PREFIX}…"
  if [[ -w "${BIN_DIR}" ]]; then
    curl -fsSL https://raw.githubusercontent.com/pimalaya/himalaya/master/install.sh \
      | PREFIX="${PREFIX}" sh
  else
    curl -fsSL https://raw.githubusercontent.com/pimalaya/himalaya/master/install.sh \
      | sudo PREFIX="${PREFIX}" sh
  fi
  # Ensure PATH sees it even if installer used a different layout.
  if ! have himalaya && [[ -x "${BIN_DIR}/himalaya" ]]; then
    true
  fi
  himalaya --version | head -1
}

install_agentcookie() {
  local version="1.0.0"
  local archive="agentcookie_${version}_linux_amd64.tar.gz"
  local url="https://github.com/mvanhorn/agentcookie/releases/download/v${version}/${archive}"
  local tmp
  tmp="$(mktemp -d)"

  if have agentcookie && [[ "$(agentcookie version 2>/dev/null || true)" == "${version}" ]]; then
    echo "[job-agent] agentcookie ${version} already present"
    return 0
  fi

  echo "[job-agent] installing agentcookie ${version}…"
  curl -fsSL -o "${tmp}/${archive}" "${url}"
  curl -fsSL -o "${tmp}/checksums.txt" \
    "https://github.com/mvanhorn/agentcookie/releases/download/v${version}/checksums.txt"
  (
    cd "${tmp}"
    sha256sum -c checksums.txt --ignore-missing
    tar -xzf "${archive}"
  )
  install_bin "${tmp}/agentcookie"
  rm -rf "${tmp}"
  agentcookie version
}

install_tailscale_cli() {
  if have tailscale && have tailscaled; then
    echo "[job-agent] tailscale already present"
    return 0
  fi
  if [[ ! -f /usr/share/keyrings/tailscale-archive-keyring.gpg ]]; then
    echo "[job-agent] installing Tailscale apt repo…"
    curl -fsSL https://pkgs.tailscale.com/stable/ubuntu/noble.noarmor.gpg \
      | sudo tee /usr/share/keyrings/tailscale-archive-keyring.gpg >/dev/null
    curl -fsSL https://pkgs.tailscale.com/stable/ubuntu/noble.tailscale-keyring.list \
      | sudo tee /etc/apt/sources.list.d/tailscale.list >/dev/null
    sudo apt-get update -qq
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq tailscale
  else
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq tailscale || true
  fi
  have tailscale && echo "[job-agent] tailscale: $(tailscale version | head -1)"
}

install_himalaya
install_agentcookie
install_tailscale_cli

# Example configs (never overwrite a live config with secrets).
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
if [[ ! -f "${HOME}/.config/himalaya/config.toml" ]]; then
  cp "${ROOT}/scripts/job-agent/himalaya-config.example.toml" \
    "${HOME}/.config/himalaya/config.toml.example"
  echo "[job-agent] wrote ~/.config/himalaya/config.toml.example"
fi
if [[ ! -f "${HOME}/.config/agentcookie/sink.yaml" ]]; then
  cp "${ROOT}/scripts/job-agent/agentcookie-sink.yaml.example" \
    "${HOME}/.config/agentcookie/sink.yaml.example"
  cp "${ROOT}/scripts/job-agent/agentcookie-blocklist.yaml" \
    "${HOME}/.config/agentcookie/blocklist.yaml"
  echo "[job-agent] wrote agentcookie example configs"
fi

echo "[job-agent] install-deps complete"
