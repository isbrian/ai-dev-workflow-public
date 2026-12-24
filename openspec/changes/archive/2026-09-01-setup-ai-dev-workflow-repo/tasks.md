## 1. Repo Skeleton

- [x] 1.1 Create `rules/`, `skills/`, `templates/`, `scripts/hooks/`, `docs/` directories
- [x] 1.2 Write `README.md` describing repo purpose, core+project two-tier structure, and bootstrap usage
- [x] 1.3 Write `docs/troubleshooting.md` with the "repo moved / mount point changed → rerun install.sh" entry

## 2. workflow-bootstrap: install.sh

- [x] 2.1 Implement repo path self-resolution (`$(cd "$(dirname "$0")/.." && pwd)`) used for both symlink targets and the `@import` line
- [x] 2.2 Implement skill symlink creation limited to directories under the repo's own `skills/` (never glob `~/.claude/skills/*`)
- [x] 2.3 Implement conflict detection: abort per-skill and collect a conflict report when target exists as a real file/dir
- [x] 2.4 Implement idempotent rerun behavior (no-op when symlink already correct; recreate when repo path changed)
- [x] 2.5 Implement marker-tagged `@import` maintenance in `~/.claude/CLAUDE.md` (append if missing, rewrite in place if stale, never duplicate)
- [x] 2.6 Implement `.git/hooks/post-merge` symlink installation to `scripts/hooks/post-merge`
- [x] 2.7 Add `set -euo pipefail` and clear error messages throughout

## 3. environment-verification: verify-environment.sh

- [x] 3.1 Implement symlink validity check (valid vs broken, list broken without deleting) — unions repo-side skill names with machine-side symlinks pointing into this repo, so a symlink for a skill removed from the repo is still detected as broken (a repo-only scan would miss it)
- [x] 3.2 Implement `@import` consistency check against current resolved repo path
- [x] 3.3 Implement git working tree clean/dirty check
- [x] 3.4 Implement workflow version status output (git revision + nearest tag, or `unreleased`)

## 4. post-merge-notification: scripts/hooks/post-merge

- [x] 4.1 Implement directory-listing diff against `skills/` using `git ls-tree --name-only '<rev>:skills'` for both the before (`HEAD@{1}`) and after (`HEAD`) side — switched from the originally planned `git show ... vs ls skills` approach after testing showed `git show <rev> -- skills` lists the pathspec match itself, not the directory's contents, which silently produced a no-op diff every time
- [x] 4.2 Print reminder listing added/removed skill names and the `install.sh` instruction, only when the listing differs
- [x] 4.3 Verify the hook performs no writes (read-only) by inspection

## 5. Verification

- [x] 5.1 Run `install.sh` on a clean state and confirm symlinks + `@import` line are created correctly — tested in an isolated `/tmp` clone with a fake `$HOME` first, then approved and re-run against the real `~/.claude`
- [x] 5.2 Rerun `install.sh` and confirm idempotent no-op behavior
- [x] 5.3 Simulate a real-file conflict at a skill symlink target and confirm the script aborts with a conflict report instead of overwriting
- [x] 5.4 Run `verify-environment.sh` and confirm its output matches actual symlink/import/git state
- [x] 5.5 Add and remove a test skill directory, `git pull` on a second clone, and confirm `post-merge` prints the expected reminder without modifying any symlink
