#!/usr/bin/env python3
"""T-006 isolated behavioral tests. Never write to the real user's HOME."""
import fcntl
import json
import os
from pathlib import Path
import plistlib
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
WORKER = ROOT / 'scripts' / 'workflow-mirror.py'
INSTALLER = ROOT / 'scripts' / 'install-workflow-mirror.py'


class MirrorTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='t006-mirror-')
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.source = self.home / '.claude' / 'workflows'
        self.mirror = self.home / '.claude' / 'skills' / 'workflows'
        self.state = self.home / '.claude' / 'state' / 'workflow-mirror'
        self.baseline = self.state / 'baseline.json'
        self.source.mkdir(parents=True)
        self.mirror.mkdir(parents=True)
        for name, data in {'README.md': b'guide\n', 'a.yaml': b'id: a\n', 'b.yaml': b'id: b\n'}.items():
            (self.source / name).write_bytes(data)
            (self.mirror / name).write_bytes(data)
        (self.mirror / 'WORKFLOWS_MIRROR.md').write_bytes(b'mirror instructions\n')
        self.env = dict(os.environ, HOME=str(self.home))

    def run_worker(self, *args, expected=0, worker=WORKER):
        result = subprocess.run([sys.executable, '-B', '-I', '-S', str(worker), *args], env=self.env,
                                cwd=self.home, text=True, capture_output=True, timeout=15)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def initialize(self):
        self.run_worker('--sync')
        self.assertTrue(self.baseline.is_file())

    def tree(self):
        result = {}
        for path in self.home.rglob('*'):
            info = path.lstat()
            content = os.readlink(path) if path.is_symlink() else path.read_bytes() if path.is_file() else None
            result[str(path.relative_to(self.home))] = (info.st_mode, info.st_mtime_ns, content)
        return result

    def test_e01_initialize_equal_files(self):
        before = (self.mirror / 'a.yaml').stat().st_mtime_ns
        self.initialize()
        self.assertEqual(len(json.loads(self.baseline.read_text())['files']), 3)
        self.assertEqual((self.mirror / 'a.yaml').stat().st_mtime_ns, before)
        self.run_worker('--check')

    def test_e02_source_update(self):
        self.initialize()
        (self.source / 'a.yaml').write_bytes(b'id: changed\n')
        self.run_worker('--check', expected=1)
        self.run_worker('--sync')
        self.assertEqual((self.mirror / 'a.yaml').read_bytes(), b'id: changed\n')
        self.run_worker('--check')

    def test_e03_new_workflow(self):
        self.initialize()
        (self.source / 'new.yaml').write_bytes(b'id: new\n')
        self.run_worker('--sync')
        self.assertEqual((self.mirror / 'new.yaml').read_bytes(), b'id: new\n')
        self.run_worker('--check')

    def test_e04_mirror_edit_protected(self):
        self.initialize()
        (self.mirror / 'a.yaml').write_bytes(b'manual change\n')
        before = self.tree()
        self.assertIn('conflict', self.run_worker('--sync', expected=2))
        self.assertEqual(self.tree(), before)
        self.run_worker('--check', expected=2)

    def test_e05_full_preflight_blocks_other_update(self):
        self.initialize()
        (self.source / 'a.yaml').write_bytes(b'valid source update\n')
        (self.source / 'b.yaml').write_bytes(b'source edit\n')
        (self.mirror / 'b.yaml').write_bytes(b'mirror edit\n')
        before = self.tree()
        self.run_worker('--sync', expected=2)
        self.assertEqual(self.tree(), before)

    def test_both_sides_same_new_content(self):
        self.initialize()
        for directory in (self.source, self.mirror):
            (directory / 'a.yaml').write_bytes(b'equal new value\n')
        before = (self.mirror / 'a.yaml').stat().st_mtime_ns
        self.run_worker('--sync')
        self.assertEqual((self.mirror / 'a.yaml').stat().st_mtime_ns, before)
        self.run_worker('--check')

    def test_e06_source_deleted(self):
        self.initialize()
        (self.source / 'a.yaml').unlink()
        before = self.tree()
        self.assertIn('Source missing', self.run_worker('--sync', expected=2))
        self.assertEqual(self.tree(), before)

    def test_e07_source_directory_missing(self):
        self.source.rename(self.source.with_name('workflows-offline'))
        before = self.tree()
        self.run_worker('--sync', expected=2)
        self.assertEqual(self.tree(), before)

    def test_source_incomplete(self):
        (self.source / 'README.md').unlink()
        self.run_worker('--sync', expected=2)
        self.assertFalse(self.baseline.exists())
        self.assertEqual((self.mirror / 'README.md').read_bytes(), b'guide\n')

    def test_e08_idempotent(self):
        self.initialize()
        before = self.tree()
        self.assertEqual(self.run_worker('--sync', '--quiet'), '')
        self.assertEqual(self.tree(), before)

    def test_e09_check_is_read_only(self):
        before = self.tree()
        self.run_worker('--check', expected=1)
        self.assertEqual(self.tree(), before)
        self.assertFalse(self.state.exists())
        self.initialize()
        (self.source / 'a.yaml').write_bytes(b'new\n')
        before = self.tree()
        self.run_worker('--check', expected=1)
        self.assertEqual(self.tree(), before)

    def test_e10_concurrent_sync_lock(self):
        self.initialize()
        with (self.state / 'sync.lock').open('r+b') as handle:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            before = self.tree()
            self.assertIn('Another synchronization', self.run_worker('--sync', expected=2))
            self.assertEqual(self.tree(), before)

    def test_e11_source_directory_symlink(self):
        other = self.source.with_name('other')
        self.source.rename(other)
        self.source.symlink_to(other, target_is_directory=True)
        self.run_worker('--sync', expected=2)
        self.assertFalse(self.baseline.exists())

    def test_e11_mirror_file_symlink(self):
        self.initialize()
        outside = self.home / 'outside'
        outside.write_bytes(b'protected\n')
        target = self.mirror / 'a.yaml'
        target.unlink()
        target.symlink_to(outside)
        self.run_worker('--sync', expected=2)
        self.assertEqual(outside.read_bytes(), b'protected\n')
        self.assertTrue(target.is_symlink())

    def test_e11_insecure_directory_permissions(self):
        self.mirror.chmod(0o777)
        self.assertIn('Unsafe directory', self.run_worker('--sync', expected=2))
        self.assertFalse(self.baseline.exists())

    def test_e11_hardlink(self):
        os.link(self.source / 'a.yaml', self.home / 'hardlink')
        self.run_worker('--sync', expected=2)
        self.assertFalse(self.baseline.exists())

    def test_e11_corrupt_baseline(self):
        self.initialize()
        self.baseline.write_bytes(b'{broken json')
        before = self.tree()
        self.run_worker('--sync', expected=2)
        self.assertEqual(self.tree(), before)

    def test_e11_fifo(self):
        os.mkfifo(self.source / 'pipe.yaml')
        self.run_worker('--sync', expected=2)
        self.assertFalse(self.baseline.exists())

    def test_e13_standalone_deployed_copy(self):
        worker = self.home / 'standalone.py'
        worker.write_bytes(WORKER.read_bytes())
        self.run_worker('--sync', worker=worker)
        self.run_worker('--check', worker=worker)

    def test_e14_no_git_or_unmanaged_file_changes(self):
        gitdir = self.mirror.parent / '.git'
        gitdir.mkdir()
        (gitdir / 'HEAD').write_bytes(b'ref: refs/heads/fixture\n')
        (gitdir / 'index').write_bytes(b'fixture index\n')
        (self.mirror / 'private.txt').write_bytes(b'private\n')
        self.initialize()
        (self.source / 'a.yaml').write_bytes(b'changed\n')
        self.run_worker('--sync')
        self.assertEqual((gitdir / 'HEAD').read_bytes(), b'ref: refs/heads/fixture\n')
        self.assertEqual((gitdir / 'index').read_bytes(), b'fixture index\n')
        self.assertEqual((self.mirror / 'WORKFLOWS_MIRROR.md').read_bytes(), b'mirror instructions\n')
        self.assertEqual((self.mirror / 'private.txt').read_bytes(), b'private\n')

    def test_e15_initial_difference_rejected(self):
        (self.mirror / 'a.yaml').write_bytes(b'unknown history\n')
        self.run_worker('--sync', expected=2)
        self.assertFalse(self.baseline.exists())
        self.assertEqual((self.mirror / 'a.yaml').read_bytes(), b'unknown history\n')

    def test_e16_known_mirror_deleted(self):
        self.initialize()
        (self.mirror / 'a.yaml').unlink()
        before = self.tree()
        self.assertIn('Known mirror file missing', self.run_worker('--sync', expected=2))
        self.assertEqual(self.tree(), before)

    def test_e17_partial_failure_then_recovery(self):
        self.initialize()
        old_baseline = self.baseline.read_bytes()
        for name in ('a.yaml', 'b.yaml'):
            (self.source / name).write_bytes(b'new ' + name.encode())
        reconcile = runpy.run_path(str(WORKER))['reconcile']
        atomic = reconcile.__globals__['atomic_write']
        def interrupted(path, data, expected):
            if path.name == 'b.yaml':
                raise OSError('simulated interruption')
            return atomic(path, data, expected)
        with patch.dict(reconcile.__globals__, atomic_write=interrupted):
            with self.assertRaises(OSError):
                reconcile(self.source, self.mirror, self.baseline, False, True)
        self.assertEqual(self.baseline.read_bytes(), old_baseline)
        self.assertEqual((self.mirror / 'a.yaml').read_bytes(), b'new a.yaml')
        self.assertEqual((self.mirror / 'b.yaml').read_bytes(), b'id: b\n')
        self.run_worker('--sync')
        self.run_worker('--check')

    def test_concurrent_new_target_not_overwritten(self):
        atomic = runpy.run_path(str(WORKER))['atomic_write']
        original_link = os.link
        target = self.mirror / 'race.yaml'
        def racing_link(src, dst):
            Path(dst).write_bytes(b'editor value\n')
            return original_link(src, dst)
        with patch.object(os, 'link', side_effect=racing_link):
            with self.assertRaises(FileExistsError):
                atomic(target, b'source value\n', None)
        self.assertEqual(target.read_bytes(), b'editor value\n')
        self.assertEqual(list(self.mirror.glob('.workflow-mirror-*')), [])


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='t006-installer-')
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.module = runpy.run_path(str(INSTALLER))

    def test_e12_launchagent_contract(self):
        worker = self.home / 'worker.py'
        state = self.home / 'state'
        interpreter = Path(sys.executable).resolve()
        plist = plistlib.loads(self.module['desired_plist'](self.home, worker, state, interpreter))
        self.assertEqual(plist['Label'], self.module['LABEL'])
        self.assertEqual(plist['ProgramArguments'], [str(interpreter), '-B', '-I', '-S', str(worker), '--sync', '--quiet'])
        self.assertEqual(plist['StartInterval'], 300)
        self.assertTrue(plist['RunAtLoad'])
        self.assertEqual(plist['EnvironmentVariables']['HOME'], str(self.home))
        self.assertNotIn(str(ROOT), '\n'.join(plist['ProgramArguments']))
        self.assertNotIn('KeepAlive', plist)

    def test_receipt_invalid_hashes_type(self):
        receipt = self.home / 'installation.json'
        receipt.write_text(json.dumps({'version': 1, 'label': self.module['LABEL'], 'sha256': ['worker', 'plist']}))
        with self.assertRaises(self.module['MirrorError']):
            self.module['load_receipt'](receipt)

    def test_receipt_wrong_label(self):
        receipt = self.home / 'installation.json'
        receipt.write_text(json.dumps({'version': 1, 'label': 'unrelated', 'sha256': {}}))
        with self.assertRaises(self.module['MirrorError']):
            self.module['load_receipt'](receipt)


if __name__ == '__main__':
    unittest.main(verbosity=2)
