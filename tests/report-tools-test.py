#!/usr/bin/env python3
"""T-022：報表工具的新舊工單識別欄位相容性回歸。"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / 'skills/scripts'


class ReportToolsTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix='t022-report-')
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.reports = self.base / 'report'
        self.reports.mkdir()
        for key, task_id in [('id', 'T-001'), ('task_id', 'T-022')]:
            (self.reports / f'{task_id}.md').write_text(
                f'---\ntype: task-report\n{key}: {task_id}\n'
                'name: 測試工單\nstatus: ✅ 完成\n'
                'started_at: 2026-11-27_0100\n'
                'completed_at: 2026-11-27_0110\n'
                'verify_status: ❌ 失敗\n---\n', encoding='utf-8')
        (self.reports / 'review.md').write_text(
            '---\ntype: review\n---\n', encoding='utf-8')

    def run_tool(self, name, *args, stdlib_only=False):
        flags = ['-I', '-B']
        if stdlib_only:
            flags.append('-S')
        result = subprocess.run(
            [sys.executable, *flags, str(SCRIPTS / name), *args],
            cwd=self.base, capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def cycle(self):
        return self.run_tool('cycle-time.py', '--dir', str(self.reports), '--format', 'json')

    def summary(self, stdlib_only=False):
        return self.run_tool('verify-status-summary.py', '--dir', str(self.base), '--format', 'json', stdlib_only=stdlib_only)

    def test_cycle_time_legacy_id(self):
        self.assertIn('T-001', [t['id'] for t in self.cycle()['tasks']])

    def test_cycle_time_current_task_id(self):
        self.assertIn('T-022', [t['id'] for t in self.cycle()['tasks']])

    def test_cycle_time_statistics(self):
        data = self.cycle()
        self.assertEqual(len(data['tasks']), 2)
        self.assertEqual(data['stats']['count'], 2)
        self.assertEqual(data['stats']['avg_seconds'], 600)

    def test_verify_summary_counts(self):
        data = self.summary()
        self.assertEqual(data['total_tasks'], 2)
        self.assertEqual(data['enabled_count'], 2)
        self.assertEqual(data['by_status']['❌ 失敗'], 2)

    def test_verify_summary_legacy_id(self):
        self.assertIn('T-001', [t['id'] for t in self.summary()['failed_cases']])

    def test_verify_summary_current_task_id(self):
        self.assertIn('T-022', [t['id'] for t in self.summary()['failed_cases']])

    def _write_extra(self, name, id_lines):
        (self.reports / name).write_text(
            '---\ntype: task-report\n' + id_lines +
            'name: 測試工單\nstatus: ✅ 完成\n'
            'started_at: 2026-11-27_0100\n'
            'completed_at: 2026-11-27_0110\n'
            'verify_status: ❌ 失敗\n---\n', encoding='utf-8')

    def test_task_id_takes_precedence_over_id(self):
        # T-024：兩者並存且不同時，以現行慣例 task_id 為準。
        self._write_extra('both.md', 'task_id: T-100\nid: T-099\n')
        cycle_ids = [t['id'] for t in self.cycle()['tasks']]
        self.assertIn('T-100', cycle_ids)
        self.assertNotIn('T-099', cycle_ids)
        summary_ids = [t['id'] for t in self.summary()['failed_cases']]
        self.assertIn('T-100', summary_ids)
        self.assertNotIn('T-099', summary_ids)

    def test_missing_both_ids_falls_back_to_placeholder(self):
        # T-024：兩者皆缺時顯示 ?，不中斷整份報表。
        self._write_extra('none.md', '')
        self.assertIn('?', [t['id'] for t in self.cycle()['tasks']])
        self.assertIn('?', [t['id'] for t in self.summary()['failed_cases']])

    def test_verify_summary_stdlib_fallback(self):
        data = self.summary(stdlib_only=True)
        self.assertEqual({t['id'] for t in data['failed_cases']}, {'T-001', 'T-022'})


if __name__ == '__main__':
    unittest.main(verbosity=2)
