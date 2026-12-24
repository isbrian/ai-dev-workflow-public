## ADDED Requirements

### Requirement: Directory-Diff Based Change Detection
The `post-merge` git hook SHALL detect additions or removals to the repo's `skills/` directory listing by comparing it before and after the merge, and SHALL NOT inspect file contents within existing skill directories to make this determination.

#### Scenario: Skill directory added by the pull
- **WHEN** `git pull` brings in a new directory under `skills/` that did not exist before the merge
- **THEN** the hook prints a reminder naming the new skill and instructing the user to run `install.sh`

#### Scenario: Skill directory removed by the pull
- **WHEN** `git pull` removes a directory under `skills/` that existed before the merge
- **THEN** the hook prints a reminder naming the removed skill

#### Scenario: Content-only change within an existing skill
- **WHEN** `git pull` only modifies files inside an existing skill directory without adding or removing any directory under `skills/`
- **THEN** the hook prints no reminder

### Requirement: Read-Only Hook Behavior
The `post-merge` hook SHALL only read repository state and print output; it SHALL NOT create, modify, or delete any symlink or file outside of its own execution.

#### Scenario: Hook runs after a merge with detected changes
- **WHEN** the hook detects an added or removed skill directory
- **THEN** it completes without creating, modifying, or deleting any symlink in `~/.claude/skills/` or any file in `~/.claude/CLAUDE.md`
