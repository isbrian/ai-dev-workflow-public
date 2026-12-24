# ai-dev-workflow

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)

A version-controlled workflow kit for Claude Code: global rules, reusable process skills, safety hooks, and bootstrap/verification scripts. | [繁體中文](README.md)

## What It Is

This repository extracts reusable global rules and process skills originally scattered under `~/.claude/` into a single version-controlled repository. Using a core + project two-tier architecture, any macOS machine can reproduce the same development workflow via `git clone` and `./bootstrap/install.sh`. When Codex, Antigravity (`agy`), or Herdr (`hc`) are installed locally, their corresponding configurations are synced as well. Documentation and skills are written primarily in Traditional Chinese (`zh-TW`). See [User Guide (zh-TW)](docs/user-guide.md#這是什麼) for architecture details.

## Who It Is For / Not For

- **For**: macOS and Claude Code users (optionally using Codex, Antigravity, or Herdr) who want version-controlled process rules, workflow skills, and guardrail hooks, and are comfortable with global rules applying across all projects.
- **Not for**: Windows users (several scripts and the optional Workflow Mirror rely on macOS-native tools; Windows is not supported), or users who do not want skill symlinks and global `@import` rules under `~/.claude/`.

## What Install Changes

Running `./bootstrap/install.sh` (offline by default) will:
- Create symlinks in `~/.claude/skills/` pointing to `skills/` (and restored `vendor/` skills) in this repo without overwriting existing real directories
- Maintain the core `@import` line and any enabled optional module `@import` lines in `~/.claude/CLAUDE.md` (**affects all projects** unless overridden in a project's own `CLAUDE.md`)
- Deploy hook scripts from `hooks/` to `~/.claude/scripts/` (backing up modified files first) and print a recommended `~/.claude/settings.json` snippet (**never** auto-edits `settings.json`)
- Sync managed rule blocks, skill symlinks, or Herdr templates if `~/.codex/`, `~/.gemini/`, or `~/.local/bin/hc` exist locally
- Conditionally: create an example `~/.claude/workspace.yaml` if it does not exist; deploy the `~/.local/bin/git` guard shim only for the legacy layout (when `~/.claude/skills/` is itself a git repo); create post-merge/pre-push symlinks in this repo's `.git/hooks/`

See [SECURITY.md](SECURITY.md) and [User Guide — Local Files Modified](docs/user-guide.md#安裝會修改哪些本機檔案) for the full path list, security boundaries, and manual uninstall steps.

## Prerequisites

- **OS**: macOS (Windows is not supported)
- **Required**: Claude Code, `git`, `python3` (on macOS, install Xcode Command Line Tools via `xcode-select --install` to get `git` and `python3`)
- **Recommended**: Node.js (required by the `destructive-check.js` and `check-unicode-safety.js` safety hooks; if it is not installed, `install.sh` will not suggest registering them and `verify-environment.sh` will not require them)
- **Development / testing only**: Python 3.11 + `uv` 0.9.2+ (see [Developer Guide — Python Dev Environment](docs/developer-guide.md#python-開發工具環境t-022))

## Quick Start

```bash
git clone <this-repo> ~/dev/ai-dev-workflow
cd ~/dev/ai-dev-workflow
./bootstrap/install.sh --with-vendors   # New machine: also restore vendor third-party skills (requires network); omit --with-vendors for offline install
```

Merge the hook registration JSON printed by `install.sh` into `~/.claude/settings.json`, then verify your environment:

```bash
./scripts/verify-environment.sh
```

See [docs/user-guide.md](docs/user-guide.md) for daily re-runs (offline sync), optional components, Codex/Antigravity sync, and update workflows.

## Global Rules & Optional Modules

`install.sh` attaches the core rules ([rules/CLAUDE.md](rules/CLAUDE.md)) to `~/.claude/CLAUDE.md` via `@import` (covering document output standards, collaboration/communication baselines, Leader role rules for Herdr, and cross-skill routing). Personal workflow preferences are split into four optional modules (`zh-tw`, `dispatch-default`, `rule-enforcement`, `ponytail`) that are **all disabled by default** and enabled explicitly with `./bootstrap/install.sh --rule-modules=<list|all|none>`. See [User Guide — Global Rules & Optional Modules](docs/user-guide.md#全域規則與選用模組) for full module details.

## Documentation & License

| Path | Description |
|------|-------------|
| [docs/user-guide.md](docs/user-guide.md) | **User Guide (zh-TW)**: minimal install & optional components, global rule modules, local file changes, Workflow Mirror, Codex/Antigravity sync, update workflow |
| [docs/developer-guide.md](docs/developer-guide.md) | **Developer Guide (zh-TW)**: Python dev environment, environment & hook verification, git hooks/guard, `third_party` pinning, test suite & CI, versioning/tag rules |
| [docs/整體作業流程圖表報告_2026-12-23.md](docs/整體作業流程圖表報告_2026-12-23.md) | End-to-end workflow diagrams (zh-TW) |
| [docs/troubleshooting.md](docs/troubleshooting.md) | Troubleshooting & FAQ (zh-TW) |
| [SECURITY.md](SECURITY.md) | Security boundaries, local file scope, manual removal steps, and vulnerability reporting |
| [CONTRIBUTING.md](CONTRIBUTING.md) / [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) | Contributing guide and Code of Conduct |
| [docs/migration.md](docs/migration.md), [docs/specs/](docs/specs/), [openspec/changes/archive/](openspec/changes/archive/) | Historical migration log and design specifications |
| [docs/rtk-known-issues.md](docs/rtk-known-issues.md), [docs/zsh-known-issues.md](docs/zsh-known-issues.md) | Known issues for optional tools (`rtk`, `zsh`) |

> `T-xxx` IDs in documents and comments mostly refer to historical issues from the original private repo; public issues are tracked in [todo/todo.md](todo/todo.md).

License: [LICENSE](LICENSE) (MIT) | Third-party attributions: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)
