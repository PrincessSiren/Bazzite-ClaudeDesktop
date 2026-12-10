#!/usr/bin/env bash
# check-package-choice.sh — Verify the CLAUDE_PACKAGE choice (official | extra)
# selects the right APT repo and package, and that it is wired through
# setup.sh and documented in example.env. No container or network needed:
# it uses install-in-container.sh --print-apt-config, which changes nothing.
# Exits 1 if any check fails.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SETUP_SCRIPT="${REPO_ROOT}/setup.sh"
INSTALL_SCRIPT="${REPO_ROOT}/scripts/install-in-container.sh"
EXAMPLE_ENV="${REPO_ROOT}/example.env"

PASS=0
FAIL=0

RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m'

pass() { echo -e "  ${GREEN}PASS${NC}  $1"; PASS=$((PASS + 1)); }
fail() { echo -e "  ${RED}FAIL${NC}  $1"; FAIL=$((FAIL + 1)); }

# print_config [choice] — run the install script in print-only mode.
print_config() {
    bash "${INSTALL_SCRIPT}" --print-apt-config "$@" 2>/dev/null
}

# expect_config <description> <regex> [choice] — the printed config matches.
expect_config() {
    local desc="$1" regex="$2"
    shift 2
    local out
    if out="$(print_config "$@")" && grep -qE "${regex}" <<< "${out}"; then
        pass "${desc}"
    else
        fail "${desc}"
    fi
}

echo "=== Package choice (CLAUDE_PACKAGE) checks ==="

# Never run the real installer: without print mode the script would install.
if ! grep -q -- '--print-apt-config' "${INSTALL_SCRIPT}"; then
    fail "install-in-container.sh supports --print-apt-config (not running it)"
    echo ""
    echo "Results: ${PASS} passed, ${FAIL} failed."
    exit 1
fi

# Default stays Anthropic's official package
expect_config "default installs the official 'claude-desktop' package" \
    '^CLAUDE_APT_PACKAGE=claude-desktop$'
expect_config "default uses Anthropic's APT repo" \
    '^CLAUDE_APT_REPO=deb .*https://downloads\.claude\.ai/claude-desktop/apt/stable stable main$'

expect_config "'official' installs the 'claude-desktop' package" \
    '^CLAUDE_APT_PACKAGE=claude-desktop$' official

# claude-desktop-extra (patrickjaja): adds themes, profiles, etc.
expect_config "'extra' installs the 'claude-desktop-extra' package" \
    '^CLAUDE_APT_PACKAGE=claude-desktop-extra$' extra
expect_config "'extra' uses the claude-desktop-extra flat APT repo" \
    '^CLAUDE_APT_REPO=deb .*https://patrickjaja\.github\.io/claude-desktop-extra/deb/ \./$' extra
expect_config "'extra' fetches the claude-desktop-extra signing key" \
    '^CLAUDE_APT_KEY_URL=https://patrickjaja\.github\.io/claude-desktop-extra/gpg-key\.asc$' extra

# Both sources share one .list file, so switching replaces the other source
official_list="$(print_config official | sed -n 's/^CLAUDE_APT_LIST=//p')"
extra_list="$(print_config extra | sed -n 's/^CLAUDE_APT_LIST=//p')"
if [[ -n "${official_list}" && "${official_list}" == "${extra_list}" ]]; then
    pass "both choices write the same APT source file (${official_list})"
else
    fail "both choices must write the same APT source file (official='${official_list}', extra='${extra_list}')"
fi

# A typo must stop the install instead of silently picking a default
if bash "${INSTALL_SCRIPT}" --print-apt-config bogus >/dev/null 2>&1; then
    fail "an unknown CLAUDE_PACKAGE value is rejected"
else
    pass "an unknown CLAUDE_PACKAGE value is rejected"
fi

# setup.sh passes the choice into the container, and example.env documents it
if grep -qE -- '-- bash "\$\{INSTALL_SCRIPT_TMP\}" "\$\{CLAUDE_PACKAGE\}"' "${SETUP_SCRIPT}"; then
    pass "setup.sh passes CLAUDE_PACKAGE to the install script"
else
    fail "setup.sh passes CLAUDE_PACKAGE to the install script"
fi
if grep -qE '^CLAUDE_PACKAGE="official"' "${EXAMPLE_ENV}"; then
    pass "example.env documents CLAUDE_PACKAGE (default official)"
else
    fail "example.env documents CLAUDE_PACKAGE (default official)"
fi

echo ""
echo "Results: ${PASS} passed, ${FAIL} failed."

if [[ "${FAIL}" -gt 0 ]]; then
    exit 1
fi
