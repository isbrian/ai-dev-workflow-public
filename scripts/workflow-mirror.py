#!/usr/bin/env python3
"""T-006: safe one-way workflow mirror; no workflow execution or Git writes."""

import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys
import tempfile


class MirrorError(Exception):
    pass


def managed(name):
    return name == 'README.md' or (name.endswith('.yaml') and '/' not in name and name not in ('.yaml', '..'))


def digest(data):
    return hashlib.sha256(data).hexdigest()


def require_dir(path, create=False):
    # All descendants below the canonical HOME must be real directories.
    if create:
        try:
            path.mkdir(mode=0o700)
        except FileExistsError:
            pass
    info = path.lstat()
    if not stat.S_ISDIR(info.st_mode):
        raise MirrorError(f'Not a real directory: {path}')
    if info.st_uid != os.getuid() or info.st_mode & 0o022:
        raise MirrorError(f'Unsafe directory ownership or permissions: {path}')


def read_regular(path):
    try:
        info = path.lstat()
    except FileNotFoundError:
        return None
    if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
        raise MirrorError(f'Not a single-link regular file: {path}')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, 'rb') as handle:
        before = os.fstat(handle.fileno())
        if not stat.S_ISREG(before.st_mode) or before.st_nlink != 1:
            raise MirrorError(f'Unsafe file: {path}')
        data = handle.read()
        after = os.fstat(handle.fileno())
        if (before.st_size, before.st_mtime_ns, before.st_ctime_ns) != (after.st_size, after.st_mtime_ns, after.st_ctime_ns):
            raise MirrorError(f'File changed during read: {path}')
    return data


def snapshot(directory):
    require_dir(directory)
    result = {}
    for path in sorted(directory.iterdir()):
        if managed(path.name):
            data = read_regular(path)
            if data is None:
                raise MirrorError(f'File disappeared during scan: {path}')
            result[path.name] = data
    return result


def load_baseline(path):
    data = read_regular(path)
    if data is None:
        return {}, None
    try:
        document = json.loads(data)
        if not isinstance(document, dict) or document.get('version') != 1:
            raise ValueError('unsupported baseline version')
        baseline = document['files']
        if not isinstance(baseline, dict) or not baseline:
            raise ValueError('invalid baseline files')
        for name, sha in baseline.items():
            if not managed(name) or not isinstance(sha, str) or not re.fullmatch(r'[0-9a-f]{64}', sha):
                raise ValueError('invalid baseline entry')
        return baseline, data
    except (ValueError, KeyError, TypeError) as exc:
        raise MirrorError('Invalid baseline; manual inspection required') from exc


def atomic_write(path, data, expected):
    """Same-directory atomic update; refuse changed targets before publishing."""
    require_dir(path.parent)
    if read_regular(path) != expected:
        raise MirrorError(f'Target changed before write: {path}')
    mode = 0o600 if expected is None else stat.S_IMODE(path.lstat().st_mode) & 0o777
    fd, name = tempfile.mkstemp(prefix='.workflow-mirror-', dir=path.parent)
    temporary = Path(name)
    try:
        with os.fdopen(fd, 'wb') as handle:
            os.fchmod(handle.fileno(), mode)
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        if read_regular(path) != expected:
            raise MirrorError(f'Target changed during preparation: {path}')
        if expected is None:
            # Atomic creation cannot overwrite a concurrently created target.
            os.link(temporary, path)
        else:
            # External editors do not participate in our lock. This check
            # narrows, but cannot eliminate, the check-to-replace race.
            os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def reconcile(source, mirror, baseline_path, check, quiet):
    src = snapshot(source)
    dst = snapshot(mirror)
    if 'README.md' not in src or not any(name.endswith('.yaml') for name in src):
        raise MirrorError('Source incomplete: README.md and at least one YAML required')
    baseline, previous = load_baseline(baseline_path)
    next_baseline = {}
    updates = []
    problems = []
    for name in sorted(set(src) | set(dst) | set(baseline)):
        if name not in src:
            problems.append(f'Source missing; mirror retained: {name}')
            continue
        source_sha = digest(src[name])
        if name not in dst:
            if name in baseline:
                problems.append(f'Known mirror file missing; manual review required: {name}')
                continue
            updates.append(name)
        elif src[name] != dst[name]:
            if name not in baseline or digest(dst[name]) != baseline[name]:
                problems.append(f'Mirror conflict; no overwrite: {name}')
                continue
            updates.append(name)
        next_baseline[name] = source_sha
    if problems:
        for problem in problems:
            print(problem, file=sys.stderr)
        return 2
    baseline_changed = next_baseline != baseline
    if check:
        for name in updates:
            print(f'Drift: {name}')
        if baseline_changed:
            print('Synchronization baseline needs initialization or update')
        if not updates and not baseline_changed:
            print(f'OK: {len(src)} managed files match the baseline')
            return 0
        return 1
    # Validate the full plan before publishing any workflow file.
    if snapshot(source) != src or snapshot(mirror) != dst or read_regular(baseline_path) != previous:
        raise MirrorError('Directories or baseline changed during preflight')
    for name in updates:
        require_dir(source)
        if read_regular(source / name) != src[name]:
            raise MirrorError(f'Source changed before copy: {name}')
        atomic_write(mirror / name, src[name], dst.get(name))
        print(f'Mirrored: {name}')
    # Commit the baseline only after verifying the complete mirrored snapshot.
    if snapshot(source) != src or snapshot(mirror) != src:
        raise MirrorError('Content changed during synchronization; baseline retained')
    if baseline_changed:
        data = (json.dumps({'version': 1, 'files': next_baseline}, sort_keys=True, indent=2) + '\n').encode('utf-8')
        atomic_write(baseline_path, data, previous)
    if not quiet or updates or baseline_changed:
        print(f'OK: {len(src)} managed files; {len(updates)} mirrored')
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--check', action='store_true', help='Read-only drift detection')
    mode.add_argument('--sync', action='store_true', help='Safe one-way synchronization')
    parser.add_argument('--quiet', action='store_true', help='Suppress unchanged sync messages')
    args = parser.parse_args()
    home = Path.home().resolve(strict=True)
    claude = home / '.claude'
    source = claude / 'workflows'
    skills = claude / 'skills'
    mirror = skills / 'workflows'
    state = claude / 'state'
    state_dir = state / 'workflow-mirror'
    baseline = state_dir / 'baseline.json'
    try:
        for path in (claude, source, skills, mirror):
            require_dir(path)
        if args.check:
            for path in (state, state_dir):
                if path.exists() or path.is_symlink():
                    require_dir(path)
            return reconcile(source, mirror, baseline, True, args.quiet)
        require_dir(state, create=True)
        require_dir(state_dir, create=True)
        lock = state_dir / 'sync.lock'
        fd = os.open(lock, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
        with os.fdopen(fd, 'r+b') as handle:
            info = os.fstat(handle.fileno())
            if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
                raise MirrorError('Unsafe lock file')
            try:
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise MirrorError('Another synchronization is running')
            return reconcile(source, mirror, baseline, False, args.quiet)
    except (OSError, MirrorError) as exc:
        print(f'workflow-mirror: {exc}', file=sys.stderr)
        return 2


if __name__ == '__main__':
    sys.exit(main())
