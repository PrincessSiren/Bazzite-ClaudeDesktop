#!/usr/bin/env bash
# install-in-container.sh — Runs INSIDE the claude-desktop Distrobox container.
# Installs Claude Desktop (via APT repo) and the MCP filesystem server (Node.js).
# Safe to re-run for updates.
#
# Usage: install-in-container.sh [--print-apt-config] [official|extra]
#   official  Anthropic's official claude-desktop package (default)
#   extra     claude-desktop-extra (https://github.com/patrickjaja/claude-desktop-extra):
#             the official app plus Linux extras such as custom themes and
#             profiles. It Conflicts/Replaces claude-desktop, so apt swaps one
#             for the other when the choice changes.
#   --print-apt-config  print the selected repo and package, change nothing
#
# setup.sh passes CLAUDE_PACKAGE from .env. Both packages install
# /usr/bin/claude-desktop and /usr/share/applications/com.anthropic.Claude.desktop.
set -euo pipefail

PRINT_ONLY=false
if [[ "${1:-}" == "--print-apt-config" ]]; then
    PRINT_ONLY=true
    shift
fi
CLAUDE_PACKAGE="${1:-official}"

# Both choices write this one file, so switching replaces the other source.
CLAUDE_APT_LIST="/etc/apt/sources.list.d/claude-desktop.list"

case "${CLAUDE_PACKAGE}" in
    official)
        # Docs: https://code.claude.com/docs/en/desktop-linux
        CLAUDE_SOURCE_NAME="Anthropic's official"
        CLAUDE_APT_KEY_URL="https://downloads.claude.ai/claude-desktop/key.asc"
        CLAUDE_APT_KEYRING="/usr/share/keyrings/claude-desktop-archive-keyring.asc"
        CLAUDE_APT_REPO="deb [arch=amd64,arm64 signed-by=${CLAUDE_APT_KEYRING}] https://downloads.claude.ai/claude-desktop/apt/stable stable main"
        CLAUDE_APT_PACKAGE="claude-desktop"
        ;;
    extra)
        # Flat repository (suite "./"), signed with the key published in the
        # project README (fingerprint 825A 7D15 D78B ABE4 5646 D5DF 3824 09F5 9790 8867).
        CLAUDE_SOURCE_NAME="claude-desktop-extra"
        CLAUDE_APT_KEY_URL="https://patrickjaja.github.io/claude-desktop-extra/gpg-key.asc"
        CLAUDE_APT_KEYRING="/usr/share/keyrings/claude-desktop-extra.asc"
        CLAUDE_APT_REPO="deb [arch=amd64,arm64 signed-by=${CLAUDE_APT_KEYRING}] https://patrickjaja.github.io/claude-desktop-extra/deb/ ./"
        CLAUDE_APT_PACKAGE="claude-desktop-extra"
        ;;
    *)
        echo "[ERROR] Unknown CLAUDE_PACKAGE '${CLAUDE_PACKAGE}': use 'official' or 'extra'." >&2
        exit 1
        ;;
esac

if [[ "${PRINT_ONLY}" == "true" ]]; then
    echo "CLAUDE_PACKAGE=${CLAUDE_PACKAGE}"
    echo "CLAUDE_APT_KEY_URL=${CLAUDE_APT_KEY_URL}"
    echo "CLAUDE_APT_KEYRING=${CLAUDE_APT_KEYRING}"
    echo "CLAUDE_APT_REPO=${CLAUDE_APT_REPO}"
    echo "CLAUDE_APT_LIST=${CLAUDE_APT_LIST}"
    echo "CLAUDE_APT_PACKAGE=${CLAUDE_APT_PACKAGE}"
    exit 0
fi

NODE_MIN_VERSION=18

info() { echo "[INFO]  $*"; }
warn() { echo "[WARN]  $*"; }

# ---------------------------------------------------------------------------
# 1. Update apt
# ---------------------------------------------------------------------------
# Drop an outdated Claude source before the first update: the retired
# aaddrick.github.io repo (it no longer serves a Release file) or the other
# CLAUDE_PACKAGE choice. Either would fail or confuse the update below.
# Step 3 rewrites the list for the selected source.
if [[ -f "${CLAUDE_APT_LIST}" ]] && [[ "$(cat "${CLAUDE_APT_LIST}")" != "${CLAUDE_APT_REPO}" ]]; then
    warn "Replacing outdated Claude Desktop APT source in ${CLAUDE_APT_LIST}"
    sudo rm -f "${CLAUDE_APT_LIST}" /usr/share/keyrings/claude-desktop.gpg
fi
# claude-desktop-extra's own install.sh writes a DEB822 source for the same
# repo with a different Signed-By, which apt rejects alongside ours.
EXTRA_SOURCES="/etc/apt/sources.list.d/claude-desktop.sources"
if grep -qs "patrickjaja.github.io/claude-desktop-extra" "${EXTRA_SOURCES}"; then
    warn "Removing ${EXTRA_SOURCES} (written by claude-desktop-extra's installer; replaced by ${CLAUDE_APT_LIST})"
    sudo rm -f "${EXTRA_SOURCES}" /etc/apt/keyrings/claude-desktop.gpg
fi

info "Updating apt package index..."
sudo apt-get update -qq

# ---------------------------------------------------------------------------
# 2. Install Electron runtime dependencies
# ---------------------------------------------------------------------------
info "Installing runtime dependencies..."
sudo apt-get install -y --no-install-recommends \
    wget \
    curl \
    ca-certificates \
    gnupg \
    git \
    libasound2t64 \
    libatk1.0-0 \
    libatk-bridge2.0-0 \
    libcups2 \
    libdbus-1-3 \
    libdrm2 \
    libgbm1 \
    libgtk-3-0 \
    libnspr4 \
    libnss3 \
    libpango-1.0-0 \
    libxcomposite1 \
    libxcursor1 \
    libxdamage1 \
    libxext6 \
    libxfixes3 \
    libxi6 \
    libxrandr2 \
    libxss1 \
    libxtst6 \
    xdg-utils

# ---------------------------------------------------------------------------
# 3. Add Claude Desktop APT repository (idempotent)
# ---------------------------------------------------------------------------
info "Adding ${CLAUDE_SOURCE_NAME} Claude Desktop APT repository..."
sudo curl -fsSLo "${CLAUDE_APT_KEYRING}" "${CLAUDE_APT_KEY_URL}"

echo "${CLAUDE_APT_REPO}" \
    | sudo tee "${CLAUDE_APT_LIST}" > /dev/null

sudo apt-get update -qq

# ---------------------------------------------------------------------------
# 4. Install / upgrade Claude Desktop
# ---------------------------------------------------------------------------
# Switching choices swaps packages: claude-desktop-extra Conflicts with
# claude-desktop, so apt removes whichever one is not selected.
info "Installing Claude Desktop (${CLAUDE_APT_PACKAGE})..."
sudo apt-get install -y "${CLAUDE_APT_PACKAGE}"
info "Claude Desktop installed: $(dpkg-query -W -f='${Package} ${Version}' "${CLAUDE_APT_PACKAGE}") at $(command -v claude-desktop || echo 'binary not in PATH — check /usr/bin')"

# ---------------------------------------------------------------------------
# 5. Install Node.js LTS (required for MCP server)
# ---------------------------------------------------------------------------
node_needs_install=true

if command -v node &>/dev/null; then
    node_ver=$(node -e 'process.stdout.write(String(process.versions.node.split(".")[0]))')
    if (( node_ver >= NODE_MIN_VERSION )); then
        info "Node.js v${node_ver} already installed (>= ${NODE_MIN_VERSION}) — skipping."
        node_needs_install=false
    else
        warn "Node.js v${node_ver} is below minimum (${NODE_MIN_VERSION}), upgrading..."
    fi
fi

if [[ "${node_needs_install}" == "true" ]]; then
    info "Installing Node.js LTS via NodeSource..."
    curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -
    sudo apt-get install -y nodejs
    info "Node.js $(node --version) installed."
fi

# ---------------------------------------------------------------------------
# 6. Install MCP filesystem server
# ---------------------------------------------------------------------------
info "Installing @modelcontextprotocol/server-filesystem..."
# A user-level Node (e.g. nvm in the shared home dir) has a user-writable
# prefix and is not on sudo's PATH, so only use sudo when it is needed.
if [[ -w "$(npm prefix -g)" ]]; then
    npm install -g @modelcontextprotocol/server-filesystem
else
    sudo env "PATH=${PATH}" npm install -g @modelcontextprotocol/server-filesystem
fi
info "MCP filesystem server installed."
