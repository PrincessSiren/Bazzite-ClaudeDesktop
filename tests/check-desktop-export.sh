#!/usr/bin/env bash
# check-desktop-export.sh — Run setup.sh's desktop-integration section against
# a throwaway HOME, with distrobox, xdg-mime and update-desktop-database
# stubbed out. No container needed; nothing outside a temp dir is touched.
#
# Claude registers claude:// links for com.anthropic.Claude.desktop on every
# launch, so the container's launcher must be installed under that name, and
# another Claude install's launcher with that name must never be overwritten.
# Exits 1 if any check fails.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SETUP_SCRIPT="${REPO_ROOT}/setup.sh"

PASS=0
FAIL=0

RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m'

pass() { echo -e "  ${GREEN}PASS${NC}  $1"; PASS=$((PASS + 1)); }
fail() { echo -e "  ${RED}FAIL${NC}  $1"; FAIL=$((FAIL + 1)); }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT
APPS="${TMP}/home/.local/share/applications"
OURS="${APPS}/com.anthropic.Claude.desktop"
EXPORTED="${APPS}/claude-desktop-com.anthropic.Claude.desktop"

# Build a runner: stubs + the "5. Export" section of setup.sh, extracted
# between its APPS_DIR= line and the next numbered section header.
SECTION="$(sed -n '/^APPS_DIR=/,/^# 6\. /p' "${SETUP_SCRIPT}" | sed '$d')"
if [[ -z "${SECTION}" ]]; then
    fail "could not find the desktop-integration section in setup.sh"
    echo ""
    echo "Results: ${PASS} passed, ${FAIL} failed."
    exit 1
fi
cat > "${TMP}/run.sh" <<EOF
set -euo pipefail
HOME="\$1"
CONTAINER_NAME="claude-desktop"
info() { echo "[INFO]  \$*"; }
warn() { echo "[WARN]  \$*"; }
header() { :; }
update-desktop-database() { :; }
xdg-mime() { echo "\$*" >> "\${HOME}/xdg-mime.log"; }
# Stand-in for distrobox-export: writes the launcher the way it names it.
distrobox() {
    printf '[Desktop Entry]\nName=Claude (on claude-desktop)\nExec=/usr/sbin/distrobox-enter  -n claude-desktop  --   claude-desktop %%U\n' \\
        > "\${HOME}/.local/share/applications/claude-desktop-com.anthropic.Claude.desktop"
}
${SECTION}
EOF

run_setup() { bash "${TMP}/run.sh" "${TMP}/home" > "${TMP}/out.log" 2>&1; }

echo "=== Desktop export checks ==="

# 1. Fresh host: launcher installed under the app's own name
mkdir -p "${APPS}"
run_setup
check "fresh: launcher installed as com.anthropic.Claude.desktop" "[[ -f '${OURS}' && ! -f '${EXPORTED}' ]]"
check "fresh: launcher starts the container app" "grep -q 'distrobox-enter  *-n claude-desktop ' '${OURS}'"
check "fresh: Wayland hint added" "grep -q '^Exec=env ELECTRON_OZONE_PLATFORM_HINT=auto ' '${OURS}'"
check "fresh: claude:// links pointed at the launcher" "grep -qx 'default com.anthropic.Claude.desktop x-scheme-handler/claude' '${TMP}/home/xdg-mime.log'"

# 2. Re-run: still one launcher, Wayland hint not duplicated
run_setup
check "re-run: still exactly one Claude launcher" "[[ \$(ls '${APPS}' | wc -l) -eq 1 ]]"
check "re-run: Wayland hint applied once" "[[ \$(grep -c 'ELECTRON_OZONE_PLATFORM_HINT' '${OURS}') -eq 1 ]]"

# 3. Another Claude install owns the name: never overwritten, warned about
rm -rf "${TMP:?}/home"
mkdir -p "${APPS}"
printf '[Desktop Entry]\nName=Claude\nExec=/home/user/AppImages/claude.appimage %%u\n' > "${OURS}"
run_setup
check "other install: its launcher is left untouched" "grep -q 'claude.appimage' '${OURS}' && ! grep -q distrobox '${OURS}'"
check "other install: a warning names it" "grep -q 'another Claude Desktop launcher' '${TMP}/out.log'"
check "other install: container launcher kept under the distrobox name" "grep -q 'distrobox-enter' '${EXPORTED}'"
check "other install: claude:// links not changed" "[[ ! -f '${TMP}/home/xdg-mime.log' ]]"

echo ""
echo "Results: ${PASS} passed, ${FAIL} failed."

if [[ "${FAIL}" -gt 0 ]]; then
    exit 1
fi
