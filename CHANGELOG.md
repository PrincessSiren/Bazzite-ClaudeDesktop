# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed
- New `CLAUDE_PACKAGE` setting in `.env`: `official` (default) installs Anthropic's `claude-desktop`; `extra` installs the community `claude-desktop-extra` package, which adds custom themes, profiles and other Linux extras. Switching and re-running setup swaps the packages
- Install Claude Desktop from Anthropic's official APT repo (`downloads.claude.ai`); the retired community repo is removed automatically on upgrade

### Fixed
- MCP config is written to `~/.config/Claude` (where Claude Desktop reads it), migrating any config from the old lowercase path
- The host launcher is now installed as `com.anthropic.Claude.desktop`, the name Claude registers `claude://` links for on every launch, and `claude://` is pointed at it. Previously sign-in links kept opening another Claude install (such as an AppImage) or nothing. A launcher with that name from another install is never overwritten; setup warns instead
- Writing the MCP config no longer makes `~/.config/Claude/claude_desktop_config.json` readable by other users: the temp file is created `0600`, matching the app's own permissions
- Desktop export targets `com.anthropic.Claude.desktop` by full path, and stale launchers exported by the old fuzzy match (including a duplicate Claude Code URL handler) are removed
- Install script reports the `claude-desktop` binary instead of the Claude Code `claude` CLI
- MCP server install no longer fails with `sudo: npm: command not found` when Node.js comes from nvm in the home directory
- Pipe into `grep -q` under `pipefail` (shellcheck SC2337) in `setup.sh` and `tests/lint.sh`; in `setup.sh` it could make an existing container look missing

### Added
- `tests/check-paths.sh` — static checks for config path, APT source, and desktop export, run in CI
- `tests/check-apt-repo.sh` — checks both APT repos are reachable without redirects (apt refuses https→http) and publish the package we install, run in CI
- `tests/check-package-choice.sh` — offline checks that `CLAUDE_PACKAGE` selects the right repo and package and is wired through `setup.sh`, run in CI
- `tests/check-desktop-export.sh` — runs setup.sh's desktop-integration section against a throwaway HOME (fresh install, re-run, another Claude install present), run in CI
- `install-in-container.sh --print-apt-config [official|extra]` prints the selected repo and package without installing anything

## [0.1.0] - 2026-04-19

### Added
- Initial Claude Desktop setup for Bazzite Linux via Distrobox (Ubuntu 24.04 container)
- `setup.sh` — idempotent host-side orchestration script with preflight checks, container creation, MCP config merging, desktop export, and Wayland support patching
- `scripts/install-in-container.sh` — installs Claude Desktop from the community APT repo, Node.js, and MCP servers inside the container
- Safe MCP config merge: preserves existing user config, only updates the `filesystem` entry
- Multi-directory filesystem MCP support via `.env` configuration
- Opt-in logging via `ENABLE_LOGGING` in `.env`
- Git installed in container so Claude Desktop can open local sessions
- `libasound2t64` (ALSA) dependency fix for silent Electron launch failures
- Pre-commit hook enforcing shellcheck and JSON validation
- GitHub Actions CI (lint workflow)
- Issue templates: bug report, feature request, improvement, documentation
- MIT license, CONTRIBUTING.md, CODEOWNERS

[Unreleased]: https://github.com/tpfirman/Bazzite-ClaudeDesktop/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/tpfirman/Bazzite-ClaudeDesktop/releases/tag/v0.1.0
