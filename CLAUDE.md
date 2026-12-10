# CLAUDE.md

This repo sets up Claude Desktop on Bazzite Linux using a Distrobox container. See README.md for user-facing docs.

## Running Tests

```bash
bash tests/lint.sh
bash tests/check-deps.sh
bash tests/check-paths.sh
bash tests/check-package-choice.sh
bash tests/check-desktop-export.sh
bash tests/check-apt-repo.sh   # needs network
```

Requires `shellcheck` and `python3`. On Ubuntu/Debian: `sudo apt-get install shellcheck`. On Bazzite: `sudo rpm-ostree install ShellCheck`.

Checks all `.sh` files with shellcheck and validates all `.json` files with `python3 -m json.tool`.

## Key Files

| File | What it does |
|---|---|
| `setup.sh` | Orchestrates everything — run on the Bazzite host |
| `scripts/install-in-container.sh` | Installs Claude Desktop `.deb`, Node.js, MCP server inside Ubuntu 24.04 container |
| `config/claude_desktop_config.example.json` | MCP config reference / multi-server example |
| `config/claude_desktop_config.json` | Local MCP config template (git-ignored) — used as the base on first install; setup.sh always overwrites only the `filesystem` entry |
| `tests/lint.sh` | Shell + JSON linting |
| `tests/check-package-choice.sh` | Offline: `CLAUDE_PACKAGE` (`official`/`extra`) selects the right repo and package, via `install-in-container.sh --print-apt-config` |
| `tests/check-desktop-export.sh` | Runs setup.sh's desktop-integration section against a throwaway HOME with stubbed distrobox/xdg-mime |
| `tests/check-apt-repo.sh` | Checks both APT repos are reachable by apt (no redirects) and publish the package we install |

## Test Driven Development
When building or planning a new feature, the first step should be to build or update a test, to ensure the end goal is met, if at all possible. When the build is finished, the test should pass. Tests should be added to the git actions that run on merge to main. Tests may be lint checks, syntax validation, or functional/integration tests as appropriate to the change.

## Development Notes

- All scripts must pass `shellcheck` with no warnings before committing (enforced by pre-commit hook and CI)
- `setup.sh` and `install-in-container.sh` must remain idempotent — safe to re-run
- Claude Desktop is installed via Anthropic's official APT repo (`downloads.claude.ai`, docs: https://code.claude.com/docs/en/desktop-linux) by default, or `claude-desktop-extra` (patrickjaja, adds themes/profiles) when `CLAUDE_PACKAGE=extra` in `.env`. Each source's repo URL, key and package are set in the `case` block at the top of `scripts/install-in-container.sh` — update them there if a source changes. Both packages install `/usr/bin/claude-desktop` and `com.anthropic.Claude.desktop` and write the same `claude-desktop.list`, so switching swaps them cleanly (extra Conflicts/Replaces claude-desktop)
- The host launcher must be named `com.anthropic.Claude.desktop`: the app registers `claude://` for that name (its desktop file and Wayland app id) in `~/.config/mimeapps.list` on every launch. setup.sh renames distrobox's `<container>-com.anthropic.Claude.desktop` export to it, but never overwrites a launcher with that name that belongs to another install (AppImage, Flatpak); it warns instead
- Tests that call `install-in-container.sh` must use `--print-apt-config` and guard that it exists first: without it the script runs the real install
- Do not overwrite `~/.config/Claude/claude_desktop_config.json` if it already exists (user may have customized it)
- The git hooks in `hooks/` are wired up by `hooks/install-hooks.sh`, which is called by `setup.sh`

## Container Runtime Notes

- The Claude Desktop binary is `claude-desktop`, not `claude`. The `claude` command inside the container resolves to the Claude Code CLI if it is installed there — never use it to launch the GUI app.
- Electron requires `libasound2t64` (ALSA) in the Ubuntu 24.04 container. Without it, `claude-desktop` exits silently with no window or error message.
- When debugging silent launch failures, run `claude-desktop` from a terminal inside the container — the official package has no launcher log, so Electron output goes to stdout/stderr.
- Use `ldd /usr/lib/claude-desktop/claude-desktop | grep "not found"` inside the container to detect any future missing shared-library dependencies.
