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

# check_source <official|extra> — check one CLAUDE_PACKAGE choice's repo.
check_source() {
    local choice="$1" config key_url repo package uri suite component dists packages_url packages_index
    echo "--- CLAUDE_PACKAGE=${choice}"

    if ! config="$(bash "${INSTALL_SCRIPT}" --print-apt-config "${choice}")"; then
        fail "install-in-container.sh --print-apt-config ${choice} failed"
        return
    fi
    key_url="$(sed -n 's/^CLAUDE_APT_KEY_URL=//p' <<< "${config}")"
    repo="$(sed -n 's/^CLAUDE_APT_REPO=//p' <<< "${config}")"
    package="$(sed -n 's/^CLAUDE_APT_PACKAGE=//p' <<< "${config}")"
    # "deb [options] <uri> <suite> [component]"; a flat repo has suite "./"
    read -r _ uri suite component <<< "$(sed -E 's/\[[^]]*\] *//' <<< "${repo}")"

    if [[ -z "${key_url}" || -z "${uri:-}" || -z "${suite:-}" || -z "${package}" ]]; then
        fail "could not read the key URL, repo or package for '${choice}'"
        return
    fi

    if [[ "${suite}" == "./" ]]; then
        dists="${uri%/}"
        packages_url="${dists}/Packages"
    else
        dists="${uri%/}/dists/${suite}"
        packages_url="${dists}/${component}/binary-amd64/Packages"
    fi

    check_no_redirect "${key_url}"
    # apt accepts either a signed InRelease or Release + detached Release.gpg.
    check_no_redirect "${dists}/Release"
    check_no_redirect "${dists}/Release.gpg"

    packages_index="$(curl -sSf --max-time 60 "${packages_url}" 2>&1)" || true
    if grep -qx "Package: ${package}" <<< "${packages_index}"; then
        pass "package '${package}' is published in ${packages_url}"
    else
        fail "package '${package}' not found in ${packages_url}"
    fi
}

# Never run the real installer: without print mode the script would install.
if ! grep -q -- '--print-apt-config' "${INSTALL_SCRIPT}"; then
    fail "install-in-container.sh supports --print-apt-config (not running it)"
else
    check_source official
    check_source extra
fi

echo ""
echo "Results: ${PASS} passed, ${FAIL} failed."

if [[ "${FAIL}" -gt 0 ]]; then
    exit 1
fi
