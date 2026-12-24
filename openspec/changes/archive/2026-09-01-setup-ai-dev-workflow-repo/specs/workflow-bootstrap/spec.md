## ADDED Requirements

### Requirement: Skill Symlink Creation
`install.sh` SHALL create an absolute-path symlink at `~/.claude/skills/<name>` for each directory found under the repo's `skills/` directory, using the repo's actual on-disk location resolved at run time.

#### Scenario: Fresh machine bootstrap
- **WHEN** `install.sh` runs on a machine with no existing `~/.claude/skills/<name>` for a repo skill
- **THEN** a symlink is created at `~/.claude/skills/<name>` pointing to the repo's `skills/<name>`

#### Scenario: Idempotent rerun
- **WHEN** `install.sh` runs again and `~/.claude/skills/<name>` already symlinks to the correct current repo path
- **THEN** the script leaves it unchanged and reports success without error

#### Scenario: Repo path changed since last run
- **WHEN** `install.sh` runs after the repo directory has moved (e.g. external drive mounted at a different path)
- **THEN** existing symlinks are recreated to point at the new resolved repo path

### Requirement: Symlink Conflict Detection
`install.sh` SHALL abort skill symlink creation for a given name and report it in a conflict list when `~/.claude/skills/<name>` already exists as a real file or directory (not a symlink), without overwriting it.

#### Scenario: Real directory exists at target path
- **WHEN** `~/.claude/skills/<name>` exists as a real directory (not a symlink) before `install.sh` runs
- **THEN** the script does not modify or delete that directory and lists `<name>` in a conflict report at the end of the run

### Requirement: Scoped Enumeration
`install.sh` SHALL only enumerate directories under the repo's own `skills/` directory when deciding what to symlink, and SHALL NOT glob or iterate over the full contents of `~/.claude/skills/`.

#### Scenario: Personal skill left untouched
- **WHEN** `~/.claude/skills/` contains a personal skill directory that has no corresponding entry in the repo's `skills/`
- **THEN** `install.sh` does not read, modify, or delete that directory

### Requirement: Rules Import Maintenance
`install.sh` SHALL maintain a single marker-tagged `@import` line in `~/.claude/CLAUDE.md` pointing at the repo's `rules/CLAUDE.md`, appending it if absent and rewriting it in place if the resolved repo path has changed, without ever producing a duplicate line.

#### Scenario: Import line missing
- **WHEN** `~/.claude/CLAUDE.md` does not contain a marker-tagged `@import` line
- **THEN** `install.sh` appends one line pointing at the current resolved `rules/CLAUDE.md` path

#### Scenario: Import line present with stale path
- **WHEN** `~/.claude/CLAUDE.md` already contains a marker-tagged `@import` line pointing at a path that no longer matches the repo's current resolved location
- **THEN** `install.sh` rewrites that line in place to the new path, without adding a second line

#### Scenario: Import line present and correct
- **WHEN** the marker-tagged `@import` line already points at the current resolved repo path
- **THEN** `install.sh` leaves `~/.claude/CLAUDE.md` unchanged

### Requirement: Post-Merge Hook Installation
`install.sh` SHALL create a symlink from `.git/hooks/post-merge` to the repo's `scripts/hooks/post-merge` file.

#### Scenario: Hook installed on bootstrap
- **WHEN** `install.sh` runs and `.git/hooks/post-merge` does not yet exist
- **THEN** a symlink is created at `.git/hooks/post-merge` pointing to `scripts/hooks/post-merge`
