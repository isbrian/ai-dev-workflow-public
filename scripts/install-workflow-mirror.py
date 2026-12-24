#!/usr/bin/env python3
"""Install, inspect or stop the opt-in macOS workflow mirror LaunchAgent."""

import argparse
import json
import os
from pathlib import Path
import plistlib
import pwd
import re
import runpy
import stat
import subprocess
import sys


LABEL = 'com.ai-dev-workflow.workflow-mirror'
SOURCE = Path(__file__).resolve().with_name('workflow-mirror.py')
helpers = runpy.run_path(str(SOURCE))
MirrorError = helpers['MirrorError']
read_regular = helpers['read_regular']
require_dir = helpers['require_dir']
atomic_write = helpers['atomic_write']
digest = helpers['digest']


def launchctl(*args, capture=False):
    return subprocess.run(['/bin/launchctl', *args], capture_output=capture, text=True, check=False)


def checked_launchctl(*args):
    result = launchctl(*args)
    if result.returncode:
        raise MirrorError(f'launchctl {args[0]} failed: exit {result.returncode}')


def ensure_dirs(paths, create):
    for path in paths:
        if create or path.exists() or path.is_symlink():
            require_dir(path, create=create)


def load_receipt(path):
    data = read_regular(path)
    if data is None:
        return {}, None
    try:
        document = json.loads(data)
        if document['version'] != 1 or document['label'] != LABEL:
            raise ValueError('wrong version or label')
        hashes = document['sha256']
        if not isinstance(hashes, dict) or set(hashes) != {'worker', 'plist'}:
            raise ValueError('wrong managed file set')
        if any(not isinstance(value, str) or not re.fullmatch(r'[0-9a-f]{64}', value) for value in hashes.values()):
            raise ValueError('invalid digest')
        return hashes, data
    except (ValueError, TypeError, KeyError) as exc:
        raise MirrorError('Invalid installation receipt; manual inspection required') from exc


def desired_plist(home, worker, state_dir, interpreter):
    return plistlib.dumps({
        'Label': LABEL,
        'ProgramArguments': [str(interpreter), '-B', '-I', '-S', str(worker), '--sync', '--quiet'],
        'EnvironmentVariables': {'HOME': str(home)},
        'RunAtLoad': True,
        'StartInterval': 300,
        'StandardOutPath': str(state_dir / 'sync.stdout.log'),
        'StandardErrorPath': str(state_dir / 'sync.stderr.log'),
    }, sort_keys=True)


def inspect_log(path):
    try:
        info = path.lstat()
    except FileNotFoundError:
        return
    if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_uid != os.getuid():
        raise MirrorError(f'Unsafe log file: {path}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument('--install', action='store_true')
    modes.add_argument('--status', action='store_true')
    modes.add_argument('--stop', action='store_true')
    args = parser.parse_args()
    try:
        if sys.platform != 'darwin' or os.getuid() == 0:
            raise MirrorError('Requires macOS and a normal user; do not use sudo')
        home = Path.home().resolve(strict=True)
        if home != Path(pwd.getpwuid(os.getuid()).pw_dir).resolve(strict=True):
            raise MirrorError('HOME differs from the current account home; refusing live service operation')
        interpreter = Path(sys.executable).resolve(strict=True)
        if not os.access(interpreter, os.X_OK):
            raise MirrorError('Python interpreter is not executable')
        for path in (home, interpreter):
            if path.is_relative_to('/Volumes'):
                raise MirrorError(f'External-volume dependency is not supported: {path}')
        claude = home / '.claude'
        state_dir = claude / 'state' / 'workflow-mirror'
        agents = home / 'Library' / 'LaunchAgents'
        directories = (claude, claude / 'state', state_dir, home / 'Library', agents)
        ensure_dirs(directories, create=False)
        worker = state_dir / 'worker.py'
        plist = agents / (LABEL + '.plist')
        receipt = state_dir / 'installation.json'
        previous_hashes, previous_receipt = load_receipt(receipt)
        current = {'worker': read_regular(worker), 'plist': read_regular(plist)}
        domain = f'gui/{os.getuid()}'
        service = f'{domain}/{LABEL}'
        if launchctl('print', domain, capture=True).returncode:
            raise MirrorError(f'LaunchAgent domain unavailable: {domain}')
        live = launchctl('print', service, capture=True)
        loaded = live.returncode == 0
        if loaded and not previous_hashes:
            raise MirrorError('A service with this label is already loaded without our installation receipt')
        if args.stop:
            if not loaded:
                print('Service not loaded; files retained')
                return 0
            if current['plist'] is None or digest(current['plist']) != previous_hashes.get('plist'):
                raise MirrorError('Cannot establish ownership of the loaded service')
            checked_launchctl('bootout', service)
            if launchctl('print', service, capture=True).returncode == 0:
                raise MirrorError('Service still loaded after bootout')
            print('Service stopped; all files and synchronization history retained')
            return 0
        wanted = {'worker': read_regular(SOURCE), 'plist': desired_plist(home, worker, state_dir, interpreter)}
        if wanted['worker'] is None:
            raise MirrorError('Missing source worker')
        wanted_hashes = {key: digest(value) for key, value in wanted.items()}
        if args.status:
            if not loaded:
                print('Service is not loaded', file=sys.stderr)
            else:
                print(live.stdout)
            if current != wanted or previous_hashes != wanted_hashes:
                raise MirrorError('Deployment missing or different from repository version')
            result = subprocess.run([str(interpreter), '-B', '-I', '-S', str(worker), '--check'], check=False)
            return result.returncode if loaded else 2
        # Never overwrite files that are neither identical nor covered by a
        # previous receipt. A changed managed file requires manual review.
        for key, data in current.items():
            if data is not None and data != wanted[key] and digest(data) != previous_hashes.get(key):
                raise MirrorError(f'Unmanaged or modified deployment file: {key}')
        preflight = subprocess.run([str(interpreter), '-B', '-I', '-S', str(SOURCE), '--check'], check=False)
        if preflight.returncode not in (0, 1):
            raise MirrorError('Workflow mirror preflight failed; service not changed')
        ensure_dirs(directories, create=True)
        for name in ('sync.stdout.log', 'sync.stderr.log'):
            inspect_log(state_dir / name)
        if loaded and (current != wanted or previous_hashes != wanted_hashes):
            checked_launchctl('bootout', service)
            loaded = False
        for key, path in (('worker', worker), ('plist', plist)):
            if current[key] != wanted[key]:
                atomic_write(path, wanted[key], current[key])
        data = (json.dumps({'version': 1, 'label': LABEL, 'sha256': wanted_hashes}, sort_keys=True, indent=2) + '\n').encode('utf-8')
        if data != previous_receipt:
            atomic_write(receipt, data, previous_receipt)
        result = subprocess.run(['/usr/bin/plutil', '-lint', str(plist)], check=False)
        if result.returncode:
            raise MirrorError('LaunchAgent plist failed validation')
        if not loaded:
            checked_launchctl('bootstrap', domain, str(plist))
        if launchctl('print', service, capture=True).returncode:
            raise MirrorError('LaunchAgent not loaded after installation')
        print(f'Loaded: {service}; interval 300 seconds; use --status for synchronization verification')
        return 0
    except (OSError, MirrorError) as exc:
        print(f'install-workflow-mirror: {exc}', file=sys.stderr)
        return 2


if __name__ == '__main__':
    sys.exit(main())
