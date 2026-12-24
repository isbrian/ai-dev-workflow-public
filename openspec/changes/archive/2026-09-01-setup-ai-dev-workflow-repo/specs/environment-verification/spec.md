## ADDED Requirements

### Requirement: Symlink Validity Check
`verify-environment.sh` SHALL check every `~/.claude/skills/<name>` symlink that corresponds to a repo skill and report whether it resolves to an existing path inside the repo, listing any broken symlinks without deleting them.

#### Scenario: All symlinks valid
- **WHEN** every repo-managed skill symlink resolves to an existing path inside the repo
- **THEN** the script reports no broken symlinks

#### Scenario: Broken symlink present
- **WHEN** a repo-managed skill symlink points at a path that no longer exists (e.g. the skill was removed from the repo)
- **THEN** the script lists that symlink as broken and takes no deletion action

### Requirement: Rules Import Consistency Check
`verify-environment.sh` SHALL check whether `~/.claude/CLAUDE.md` contains the marker-tagged `@import` line and whether its path matches the repo's current resolved location.

#### Scenario: Import line matches current repo path
- **WHEN** the marker-tagged `@import` line in `~/.claude/CLAUDE.md` points at the repo's current resolved path
- **THEN** the script reports the import as consistent

#### Scenario: Import line missing or stale
- **WHEN** the marker-tagged `@import` line is missing or points at a path different from the repo's current resolved location
- **THEN** the script flags this and does not modify the file

### Requirement: Working Tree State Check
`verify-environment.sh` SHALL report whether the repo's git working tree is clean or has uncommitted changes.

#### Scenario: Clean working tree
- **WHEN** the repo has no uncommitted changes
- **THEN** the script reports the working tree as clean

#### Scenario: Uncommitted changes present
- **WHEN** the repo has uncommitted changes
- **THEN** the script flags the working tree as dirty

### Requirement: Workflow Version Status Output
`verify-environment.sh` SHALL output the repo's current git revision and the nearest reachable tag, or explicitly report `unreleased` when no tag is reachable from the current HEAD.

#### Scenario: HEAD is at a tagged commit or descendant
- **WHEN** the current HEAD has a reachable git tag
- **THEN** the script prints the git revision and that tag

#### Scenario: HEAD has no reachable tag
- **WHEN** the current HEAD has no reachable git tag
- **THEN** the script prints the git revision and `unreleased`
