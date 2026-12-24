#!/usr/bin/env python3
"""P3: isolated repository disappearance and restoration tests.

Never unmount a volume, modify the real HOME, or invoke launchctl.
The simulated volume is a disposable directory in TemporaryDirectory.
"""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class OfflineTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='p3-offline-')
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name).resolve()
        self.home = self.base / 'home'
        self.home.mkdir()
        self.volume = self.base / 'volume'
        self.repo = self.volume / 'ai-dev-workflow'
        self.repo.mkdir(parents=True)
        self.offline = self.base / 'volume-offline'
        self.env = {
            'HOME': str(self.home),
            'PATH': os.pathsep.join((str(Path(sys.executable).resolve().parent), '/usr/bin', '/bin', '/usr/sbin', '/sbin', '/opt/homebrew/bin', '/usr/local/bin')),
            'GIT_CONFIG_NOSYSTEM': '1',
            'GIT_CONFIG_GLOBAL': os.devnull,
            'PYTHONDONTWRITEBYTECODE': '1',
            'LANG': 'en_US.UTF-8',
        }
        for name in ('bootstrap', 'hooks', 'rules', 'scripts'):
            shutil.copytree(ROOT / name, self.repo / name, ignore=shutil.ignore_patterns('__pycache__', '*.pyc'))
        skill = self.repo / 'skills' / 'fixture-skill'
        skill.mkdir(parents=True)
        (skill / 'SKILL.md').write_text('# Fixture skill\n')
        self.claude = self.home / '.claude'
        self.codex = self.home / '.codex'
        self.gemini = self.home / '.gemini'
        self.codex.mkdir()
        self.gemini.mkdir()
        (self.gemini / 'GEMINI.md').write_text('# Custom Antigravity note\n')
        self.legacy = self.claude / 'skills'
        self.legacy.mkdir(parents=True)
        self.run_cmd(['/usr/bin/git', 'init', '-q', str(self.legacy)])
        self.run_cmd(['/usr/bin/git', '-C', str(self.legacy), 'config', 'clean.requireForce', 'true'])
        self.run_cmd(['/bin/bash', str(self.repo / 'bootstrap/install.sh')])
        self.source = self.claude / 'workflows'
        self.mirror = self.claude / 'skills/workflows'
        self.state = self.claude / 'state/workflow-mirror'
        for directory in (self.source, self.mirror, self.state):
            directory.mkdir(parents=True, exist_ok=True)
        for directory in (self.source, self.mirror):
            (directory / 'README.md').write_text('fixture guide\n')
            (directory / 'a.yaml').write_text('id: a\n')
        self.worker = self.state / 'worker.py'
        shutil.copy2(self.repo / 'scripts/workflow-mirror.py', self.worker)
        self.guard = self.home / '.local/bin/git'
        self.personal = self.legacy / 'personal-fixture'
        self.personal.mkdir()
        (self.personal / 'SKILL.md').write_text('local skill\n')
        self.links = [self.legacy / 'fixture-skill', self.home / '.agents/skills/fixture-skill']
        self.run_worker('--sync')

    def run_cmd(self, args, expected=0, stdin=None, env=None):
        result = subprocess.run(args, cwd=self.home, env=env or self.env,
                                input=stdin, text=True, capture_output=True, timeout=60)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def run_worker(self, *args, expected=0):
        return self.run_cmd([sys.executable, '-B', '-I', '-S', str(self.worker), *args], expected=expected)

    def disconnect(self):
        self.volume.rename(self.offline)
        self.assertFalse(self.repo.exists())

    def reconnect(self):
        self.offline.rename(self.volume)
        self.assertTrue(self.repo.is_dir())

    def test_mirror_updates_while_repo_absent(self):
        self.disconnect()
        (self.source / 'a.yaml').write_text('id: updated\n')
        self.run_worker('--check', expected=1)
        self.run_worker('--sync')
        self.assertEqual((self.mirror / 'a.yaml').read_text(), 'id: updated\n')
        self.run_worker('--check')

    def test_mirror_conflict_while_repo_absent(self):
        self.disconnect()
        baseline = (self.state / 'baseline.json').read_bytes()
        (self.source / 'a.yaml').write_text('source update\n')
        (self.mirror / 'a.yaml').write_text('manual edit\n')
        self.assertIn('conflict', self.run_worker('--sync', expected=2))
        self.assertEqual((self.mirror / 'a.yaml').read_text(), 'manual edit\n')
        self.assertEqual((self.state / 'baseline.json').read_bytes(), baseline)

    def test_missing_local_source_stops_and_recovers(self):
        self.disconnect()
        baseline = (self.state / 'baseline.json').read_bytes()
        saved = self.source.with_name('workflows-unavailable')
        self.source.rename(saved)
        self.run_worker('--sync', expected=2)
        self.assertEqual((self.state / 'baseline.json').read_bytes(), baseline)
        self.assertEqual((self.mirror / 'a.yaml').read_text(), 'id: a\n')
        saved.rename(self.source)
        self.run_worker('--sync')
        self.run_worker('--check')

    def test_skill_links_break_and_recover_without_reinstall(self):
        targets = [os.readlink(link) for link in self.links]
        self.assertTrue(all((link / 'SKILL.md').is_file() for link in self.links))
        self.disconnect()
        for link, target in zip(self.links, targets):
            self.assertTrue(link.is_symlink())
            self.assertFalse(link.exists())
            self.assertEqual(os.readlink(link), target)
        self.assertTrue((self.personal / 'SKILL.md').is_file())
        self.reconnect()
        self.assertTrue(all((link / 'SKILL.md').is_file() for link in self.links))

    def test_claude_import_and_codex_and_gemini_copies(self):
        claude_md = self.claude / 'CLAUDE.md'
        codex_md = self.codex / 'AGENTS.md'
        gemini_md = self.gemini / 'GEMINI.md'
        rule = self.repo / 'rules/CLAUDE.md'
        original = rule.read_bytes()
        self.assertIn('@' + str(rule), claude_md.read_text())
        self.assertIn(original, codex_md.read_bytes())
        self.assertIn(original, gemini_md.read_bytes())
        self.assertIn('# Custom Antigravity note', gemini_md.read_text())
        before_codex = codex_md.read_bytes()
        before_gemini = gemini_md.read_bytes()
        # 二次執行 install.sh 應為冪等，不累積多餘空行或重複區塊
        self.run_cmd(['/bin/bash', str(self.repo / 'bootstrap/install.sh')])
        self.assertEqual(codex_md.read_bytes(), before_codex)
        self.assertEqual(gemini_md.read_bytes(), before_gemini)
        self.disconnect()
        self.assertFalse(rule.exists())
        self.assertIn('@' + str(rule), claude_md.read_text())
        self.assertEqual(codex_md.read_bytes(), before_codex)
        self.assertEqual(gemini_md.read_bytes(), before_gemini)
        self.reconnect()
        self.assertEqual(rule.read_bytes(), original)

    def test_antigravity_only_host_without_codex(self):
        agy_home = self.base / 'home-agy-only'
        (agy_home / '.gemini').mkdir(parents=True)
        (agy_home / '.gemini/GEMINI.md').write_text('')
        env = dict(self.env, HOME=str(agy_home))
        self.run_cmd(['/bin/bash', str(self.repo / 'bootstrap/install.sh')], env=env)
        link = agy_home / '.agents/skills/fixture-skill'
        self.assertTrue(link.is_symlink())
        self.assertEqual(os.readlink(link), str(self.repo / 'skills/fixture-skill'))
        gemini_md = agy_home / '.gemini/GEMINI.md'
        self.assertIn((self.repo / 'rules/CLAUDE.md').read_bytes(), gemini_md.read_bytes())
        self.assertFalse((agy_home / '.codex').exists())
        # 臨時 HOME 未建立 ~/.claude/settings.json，依 HR-1 契約會回 [E_SETTINGS_MISSING] (exit 1)
        verify_out = self.run_cmd(['/bin/bash', str(self.repo / 'scripts/verify-environment.sh')], expected=1, env=env)
        self.assertIn('[E_SETTINGS_MISSING]', verify_out)
        self.assertIn('skip: 本機沒有 ~/.codex', verify_out)
        self.assertIn('ok: ~/.agents/skills 全部指向本 repo', verify_out)
        self.assertIn('ok: ~/.gemini/GEMINI.md 的 rules/CLAUDE.md 區塊與來源一致', verify_out)

    def test_clean_guard_preserves_offline_links(self):
        self.disconnect()
        before = os.readlink(self.links[0])
        out = self.run_cmd([str(self.guard), '-C', str(self.legacy), 'clean', '-fdx'], expected=1)
        self.assertIn('[guard]', out)
        self.assertEqual(os.readlink(self.links[0]), before)
        self.assertTrue((self.personal / 'SKILL.md').is_file())
        self.run_cmd([str(self.guard), '-C', str(self.legacy), 'clean', '-ndx'])
        self.assertTrue(self.links[0].is_symlink())

    def test_local_hook_copies_match_and_remain_readable(self):
        source = self.repo / 'hooks'
        deployed = self.claude / 'scripts'
        hashes = {p.relative_to(source): hashlib.sha256(p.read_bytes()).hexdigest()
                  for p in source.rglob('*') if p.is_file() and p.suffix != '.md'}
        self.assertGreater(len(hashes), 0)
        self.disconnect()
        for relative, digest in hashes.items():
            target = deployed / relative
            self.assertFalse(target.is_symlink())
            self.assertEqual(hashlib.sha256(target.read_bytes()).hexdigest(), digest)

    def test_local_git_guard_behavior_offline(self):
        fixture = self.base / 'git-fixture'
        self.run_cmd(['/usr/bin/git', 'init', '-q', str(fixture)])
        self.run_cmd(['/usr/bin/git', '-C', str(fixture), 'remote', 'add', 'origin', 'https://example.invalid/fixture.git'])
        hook = self.claude / 'scripts/git-master-guard.sh'
        self.disconnect()
        for command, expected in [('git push origin main', 2), ('git push origin feature/fixture', 0), ('git status', 0)]:
            payload = json.dumps({'tool_name': 'Bash', 'cwd': str(fixture), 'tool_input': {'command': command}})
            self.run_cmd(['/bin/bash', str(hook)], expected=expected, stdin=payload)

    def test_relocated_repo_bootstrap_repairs_links(self):
        self.disconnect()
        moved = self.offline / 'ai-dev-workflow'
        self.run_cmd(['/bin/bash', str(moved / 'bootstrap/install.sh')])
        for link in self.links:
            self.assertEqual(os.readlink(link), str(moved / 'skills/fixture-skill'))
            self.assertTrue((link / 'SKILL.md').is_file())
        self.assertIn('@' + str(moved / 'rules/CLAUDE.md'), (self.claude / 'CLAUDE.md').read_text())
        self.run_worker('--check')


if __name__ == '__main__':
    unittest.main(verbosity=2)
