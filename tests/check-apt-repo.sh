#!/usr/bin/env bash
# check-apt-repo.sh — Verify the Claude Desktop APT repo configured in
# install-in-container.sh is reachable the way apt will reach it.
#
# apt refuses to follow an https -> http redirect, so a moved repo fails
# `apt-get update` with "does not have a Release file" even though a browser
# (or `curl -L`) loads it fine. That is how the old aaddrick.github.io repo
# broke. These checks fetch WITHOUT following redirects.
#
# Requires network access and curl. Exits 1 if any check fails.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
INSTALL_SCRIPT="${REPO_ROOT}/scripts/install-in-container.sh"

PASS=0
FAIL=0

RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m'

pass() { echo -e "  ${GREEN}PASS${NC}  $1"; PASS=$((PASS + 1)); }
fail() { echo -e "  ${RED}FAIL${NC}  $1"; FAIL=$((FAIL + 1)); }

# Read a VAR="value" assignment from the install script without executing it.
read_var() {
    sed -n -E "s/^$1=\"([^\"]*)\".*/\1/p" "${INSTALL_SCRIPT}" | head -1
}

echo "=== Claude Desktop APT repository checks ==="

KEY_URL="$(read_var CLAUDE_APT_KEY_URL)"
# CLAUDE_APT_REPO is "deb [options] <uri> <suite> <component>"
read -r _ REPO_URI SUITE COMPONENT <<< "$(read_var CLAUDE_APT_REPO | sed -E 's/\[[^]]*\] *//')"
# Package name from the `apt-get install -y <package>` line
PACKAGE="$(sed -n -E 's/^sudo apt-get install -y ([a-z0-9][a-z0-9.+-]*)$/\1/p' "${INSTALL_SCRIPT}" | head -1)"

if [[ -z "${KEY_URL}" || -z "${REPO_URI:-}" || -z "${SUITE:-}" || -z "${COMPONENT:-}" || -z "${PACKAGE}" ]]; then
    fail "could not read CLAUDE_APT_KEY_URL, CLAUDE_APT_REPO or the Claude package name from scripts/install-in-container.sh"
    echo ""
    echo "Results: ${PASS} passed, ${FAIL} failed."
    exit 1
fi

# Fetch a URL without following redirects; pass only on HTTP 200.
check_no_redirect() {
    local url="$1"
    local out code redirect
    out="$(curl -sS -o /dev/null --max-time 30 -w '%{http_code} %{redirect_url}' "${url}" 2>&1)" || out="000 ${out}"
    code="${out%% *}"
    redirect="${out#* }"
    if [[ "${code}" == "200" ]]; then
        pass "${url} -> 200"
    else
        fail "${url} -> ${code}${redirect:+ (redirects to ${redirect})}"
    fi
}

DISTS="${REPO_URI}/dists/${SUITE}"

check_no_redirect "${KEY_URL}"
# apt accepts either a signed InRelease or Release + detached Release.gpg.
check_no_redirect "${DISTS}/Release"
check_no_redirect "${DISTS}/Release.gpg"

packages_url="${DISTS}/${COMPONENT}/binary-amd64/Packages"
packages_index="$(curl -sSf --max-time 60 "${packages_url}" 2>&1)" || true
if grep -qx "Package: ${PACKAGE}" <<< "${packages_index}"; then
    pass "package '${PACKAGE}' is published in the amd64 index"
else
    fail "package '${PACKAGE}' not found in ${packages_url}"
fi

echo ""
echo "Results: ${PASS} passed, ${FAIL} failed."

if [[ "${FAIL}" -gt 0 ]]; then
    exit 1
fi
