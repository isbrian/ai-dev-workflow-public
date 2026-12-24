#!/usr/bin/env python3
"""Unit tests for herdr/bin/agy-helper.

All fake hc scripts and temporary git repos/worktrees are created strictly inside
tempfile.TemporaryDirectory() and cleaned up automatically.
"""

from __future__ import annotations

import importlib.machinery
import importlib.util
import json
import os
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

SCRIPT_PATH = Path(__file__).resolve().parent.parent / "herdr" / "bin" / "agy-helper"


def _load_agy_helper_module():
    prev_dont_write_bytecode = sys.dont_write_bytecode
    sys.dont_write_bytecode = True
    try:
        loader = importlib.machinery.SourceFileLoader("agy_helper", str(SCRIPT_PATH))
        spec = importlib.util.spec_from_loader("agy_helper", loader)
        if spec is None or spec.loader is None:
            raise ImportError(f"Unable to load spec for {SCRIPT_PATH}")
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module
    finally:
        sys.dont_write_bytecode = prev_dont_write_bytecode


AGY_HELPER = _load_agy_helper_module()


def run_helper(
    args: list[str],
    *,
    env: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    merged_env = os.environ.copy()
    merged_env["PYTHONDONTWRITEBYTECODE"] = "1"
    if env is not None:
        merged_env.update(env)
    return subprocess.run(
        [sys.executable, "-B", str(SCRIPT_PATH), *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        env=merged_env,
        check=False,
    )


def create_fake_hc(tmp_dir: Path, scenario: dict) -> tuple[Path, Path]:
    """Create an executable fake hc script driven by a JSON scenario file.

    Returns (hc_script_path, call_log_path).
    """
    state_file = tmp_dir / "hc_state.json"
    log_file = tmp_dir / "hc_calls.jsonl"
    state_file.write_text(json.dumps(scenario), encoding="utf-8")
    log_file.write_text("", encoding="utf-8")

    hc_script = tmp_dir / "fake_hc"
    hc_code = textwrap.dedent(
        f"""\
        #!{sys.executable}
        import json
        import sys
        from pathlib import Path

        state_path = Path({str(state_file)!r})
        log_path = Path({str(log_file)!r})

        argv = sys.argv[1:]
        with log_path.open("a", encoding="utf-8") as fh:
            fh.write(json.dumps(argv) + "\\n")

        state = json.loads(state_path.read_text(encoding="utf-8"))
        cmd = argv[0] if argv else ""

        def pop_step(key, default):
            steps = state.get(key)
            if isinstance(steps, list) and steps:
                val = steps[0]
                if len(steps) > 1:
                    state[key] = steps[1:]
                return val
            return state.get(key, default)

        if cmd == "ls":
            out = state.get("ls", {{"hidden_finished": 0, "terminals": []}})
            print(json.dumps(out))
            sys.exit(state.get("ls_rc", 0))

        elif cmd == "run":
            print(state.get("run_stdout", "t63 started; first message sent"))
            sys.exit(state.get("run_rc", 0))

        elif cmd == "wait":
            out = pop_step("wait_steps", {{"reason": "state"}})
            state_path.write_text(json.dumps(state), encoding="utf-8")
            print(json.dumps(out))
            sys.exit(0)

        elif cmd == "get":
            out = pop_step("get_steps", {{"address": "t63", "status": "done", "turn": 1}})
            state_path.write_text(json.dumps(state), encoding="utf-8")
            print(json.dumps(out))
            sys.exit(0)

        elif cmd == "read":
            out = pop_step("read_steps", "")
            state_path.write_text(json.dumps(state), encoding="utf-8")
            sys.stdout.write(out)
            sys.exit(0)

        elif cmd == "keys":
            sys.exit(state.get("keys_rc", 0))

        else:
            sys.stderr.write(f"unknown command: {{cmd}}\\n")
            sys.exit(2)
        """
    )
    hc_script.write_text(hc_code, encoding="utf-8")
    hc_script.chmod(hc_script.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return hc_script, log_file


def read_hc_calls(log_file: Path) -> list[list[str]]:
    lines = [line for line in log_file.read_text(encoding="utf-8").splitlines() if line.strip()]
    return [json.loads(line) for line in lines]


def init_temp_git_repo(repo_dir: Path) -> str:
    """Initialize a temporary git repo with one commit and return HEAD SHA."""
    repo_dir.mkdir(parents=True, exist_ok=True)
    subprocess.run(["git", "-C", str(repo_dir), "init"], check=True, capture_output=True)
    subprocess.run(
        ["git", "-C", str(repo_dir), "config", "user.email", "test@example.com"],
        check=True,
        capture_output=True,
    )
    subprocess.run(
        ["git", "-C", str(repo_dir), "config", "user.name", "Test User"],
        check=True,
        capture_output=True,
    )
    (repo_dir / "README.md").write_text("# Hello\n", encoding="utf-8")
    subprocess.run(["git", "-C", str(repo_dir), "add", "README.md"], check=True, capture_output=True)
    subprocess.run(
        ["git", "-C", str(repo_dir), "commit", "-m", "Initial commit"],
        check=True,
        capture_output=True,
    )
    head = subprocess.run(
        ["git", "-C", str(repo_dir), "rev-parse", "HEAD"],
        check=True,
        capture_output=True,
        text=True,
    ).stdout.strip()
    return head


class TestRoleBody(unittest.TestCase):
    def test_valid_frontmatter_stripped_and_body_preserved(self) -> None:
        self.assertEqual(AGY_HELPER.build_parser().prog, "agy-helper")
        with tempfile.TemporaryDirectory() as tmp:
            tpl = Path(tmp) / "rd-gemini.md"
            tpl.write_text(
                "---\nname: rd-gemini\ncmd: agy\n---\n\n\nYou are rd-gemini.\n\nRules:\n1. Rule one.\n",
                encoding="utf-8",
            )
            proc = run_helper(["role-body", "--template-file", str(tpl)])
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertEqual(proc.stdout, "You are rd-gemini.\n\nRules:\n1. Rule one.\n")

    def test_crlf_frontmatter_supported(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tpl = Path(tmp) / "tpl.md"
            tpl.write_bytes(b"---\r\nname: rd-gemini\r\n---\r\n\r\nLine 1\r\nLine 2\r\n")
            proc = run_helper(["role-body", "--template-file", str(tpl)])
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertEqual(proc.stdout, "Line 1\nLine 2\n")

    def test_missing_file_returns_exit_2(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            missing = Path(tmp) / "nonexistent.md"
            proc = run_helper(["role-body", "--template-file", str(missing)])
            self.assertEqual(proc.returncode, 2)
            self.assertIn("not found", proc.stderr.lower())

    def test_missing_frontmatter_returns_exit_2(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tpl = Path(tmp) / "bad.md"
            tpl.write_text("No frontmatter here.\n", encoding="utf-8")
            proc = run_helper(["role-body", "--template-file", str(tpl)])
            self.assertEqual(proc.returncode, 2)
            self.assertIn("frontmatter", proc.stderr.lower())

    def test_unclosed_frontmatter_returns_exit_2(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tpl = Path(tmp) / "unclosed.md"
            tpl.write_text("---\nname: rd-gemini\nno closing delimiter\n", encoding="utf-8")
            proc = run_helper(["role-body", "--template-file", str(tpl)])
            self.assertEqual(proc.returncode, 2)
            self.assertIn("frontmatter", proc.stderr.lower())


class TestLaunch(unittest.TestCase):
    TRUST_SCREEN = (
        "Do you trust this folder?\n"
        "> 1. Yes, I trust this folder\n"
        "  2. No, exit\n"
    )

    def test_trust_dialog_first_enter_fails_second_succeeds(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {"hidden_finished": 0, "terminals": []},
                "run_stdout": "t5z started; first message NOT sent: t5z is blocked (permission)",
                "get_steps": [
                    {
                        "address": "t5z",
                        "status": {"app": "antigravity", "state": "blocked", "kind": "permission"},
                        "first_message": {"sent": False, "reason": "blocked"},
                        "turn": 0,
                    },
                    {
                        "address": "t5z",
                        "status": {"app": "antigravity", "state": "blocked", "kind": "permission"},
                        "first_message": {"sent": False, "reason": "blocked"},
                        "turn": 0,
                    },
                    {
                        "address": "t5z",
                        "status": {"app": "antigravity", "state": "done"},
                        "first_message": {"sent": False, "reason": "blocked"},
                        "turn": 0,
                    },
                ],
                "read_steps": [
                    self.TRUST_SCREEN,
                    self.TRUST_SCREEN,
                    "Auto mode: ready\n> ",
                ],
            }
            hc_bin, log_file = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "rd-gemini",
                    "--cwd",
                    str(tmp_path),
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            data = json.loads(proc.stdout)
            self.assertTrue(data["ok"])
            self.assertEqual(data["name"], "rd-gemini")
            self.assertEqual(data["address"], "t5z")
            self.assertEqual(data["status"], "done")
            self.assertEqual(data["trust_enters_sent"], 2)
            self.assertFalse(data["first_message_sent"])
            self.assertTrue(data["needs_role_prefix"])
            self.assertFalse(data["needs_force_send"])

            calls = read_hc_calls(log_file)
            run_calls = [c for c in calls if c and c[0] == "run"]
            self.assertEqual(
                run_calls,
                [["run", "--bg", "--name", "rd-gemini", "--cwd", str(tmp_path), "rd-gemini"]],
            )
            key_calls = [c for c in calls if c and c[0] == "keys"]
            self.assertEqual(key_calls, [["keys", "rd-gemini", "enter"], ["keys", "rd-gemini", "enter"]])

    def test_first_message_sent_inferred_from_run_stdout_and_hc_bin_env(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {
                    "hidden_finished": 0,
                    "terminals": [
                        {
                            "address": "t10",
                            "name": "shell",
                            "template": "zsh",
                            "state": "live",
                            "status": "idle",
                        }
                    ],
                },
                "run_stdout": "t63 started; first message sent",
                "get_steps": [
                    {
                        "address": "t63",
                        "status": {"app": "antigravity", "state": "done"},
                        "turn": 1,
                    }
                ],
                "read_steps": ["Status: DONE\n"],
            }
            hc_bin, _ = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                ["launch", "--name", "rd-gemini", "--cwd", str(tmp_path), "--json"],
                env={"HC_BIN": str(hc_bin)},
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            data = json.loads(proc.stdout)
            self.assertTrue(data["ok"])
            self.assertEqual(data["address"], "t63")
            self.assertEqual(data["trust_enters_sent"], 0)
            self.assertTrue(data["first_message_sent"])
            self.assertFalse(data["needs_role_prefix"])
            self.assertFalse(data["needs_force_send"])

    def test_first_message_sent_detected_from_screen_rules_with_string_status(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {"hidden_finished": 0, "terminals": []},
                "run_stdout": "t70 started",
                "get_steps": [
                    {
                        "address": "t70",
                        "status": "idle",
                        "first_message": None,
                        "turn": 0,
                    }
                ],
                "read_steps": ["You are rd-gemini.\nRules:\n1. Follow spec.\n"],
            }
            hc_bin, _ = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "rd-gemini",
                    "--cwd",
                    str(tmp_path),
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            data = json.loads(proc.stdout)
            self.assertTrue(data["ok"])
            self.assertTrue(data["first_message_sent"])
            self.assertFalse(data["needs_role_prefix"])

    def test_unsafe_permission_dialog_strictly_refuses_keys(self) -> None:
        unsafe_screens = [
            "Permission required: Allow reading file outside workspace /etc/hosts?",
            "Accept this file edit to /Users/example/.zshrc?",
            "Allow reading /Users/example/.ssh/config?",
            # Adversarial: trust text + unsafe permission text on same screen
            f"{self.TRUST_SCREEN}\nPermission required: outside workspace",
        ]
        for screen_text in unsafe_screens:
            with self.subTest(screen_text=screen_text):
                with tempfile.TemporaryDirectory() as tmp:
                    tmp_path = Path(tmp)
                    scenario = {
                        "ls": {"hidden_finished": 0, "terminals": []},
                        "run_stdout": "t80 started; first message NOT sent",
                        "get_steps": [
                            {
                                "address": "t80",
                                "status": {
                                    "app": "antigravity",
                                    "state": "blocked",
                                    "kind": "permission",
                                },
                                "first_message": {"sent": False},
                            }
                        ],
                        "read_steps": [screen_text],
                    }
                    hc_bin, log_file = create_fake_hc(tmp_path, scenario)
                    proc = run_helper(
                        [
                            "launch",
                            "--name",
                            "rd-gemini",
                            "--cwd",
                            str(tmp_path),
                            "--hc-bin",
                            str(hc_bin),
                            "--json",
                        ]
                    )
                    self.assertEqual(proc.returncode, 1)
                    data = json.loads(proc.stdout)
                    self.assertFalse(data["ok"])
                    self.assertEqual(data["reason"], "BLOCKED_UNSAFE_DIALOG")
                    self.assertEqual(data["trust_enters_sent"], 0)
                    calls = read_hc_calls(log_file)
                    key_calls = [c for c in calls if c and c[0] == "keys"]
                    self.assertEqual(key_calls, [], "MUST NEVER send keys on unsafe dialog")

    def test_single_rd_conflict_blocks_launch(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {
                    "hidden_finished": 0,
                    "terminals": [
                        {
                            "address": "t22",
                            "name": "rd-codex",
                            "template": "rd-codex",
                            "state": "live",
                            "status": "working",
                        }
                    ],
                }
            }
            hc_bin, log_file = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "rd-gemini",
                    "--cwd",
                    str(tmp_path),
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 1)
            data = json.loads(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertEqual(data["reason"], "SINGLE_RD_CONFLICT")
            calls = read_hc_calls(log_file)
            self.assertEqual(calls, [["ls"]], "hc run must not be called on RD conflict")

    def test_duplicate_name_blocks_launch(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {
                    "hidden_finished": 0,
                    "terminals": [
                        {
                            "address": "t23",
                            "name": "custom-agy",
                            "template": "custom",
                            "state": "finished",
                            "status": "done",
                        }
                    ],
                }
            }
            hc_bin, log_file = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "custom-agy",
                    "--cwd",
                    str(tmp_path),
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 1)
            data = json.loads(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertEqual(data["reason"], "NAME_ALREADY_EXISTS")
            self.assertEqual(read_hc_calls(log_file), [["ls"]])

    def test_announcement_banner_fake_blocked_sets_needs_force_send(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {"hidden_finished": 0, "terminals": []},
                "run_stdout": "t91 started; first message sent",
                "get_steps": [
                    {
                        "address": "t91",
                        "status": {"app": "antigravity", "state": "blocked", "msg": "Update available"},
                        "first_message": {"sent": True},
                    }
                ],
                "read_steps": ["New version available!\nAuto mode: enabled\n> "],
            }
            hc_bin, log_file = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "rd-gemini",
                    "--cwd",
                    str(tmp_path),
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            data = json.loads(proc.stdout)
            self.assertTrue(data["ok"])
            self.assertTrue(data["needs_force_send"])
            self.assertTrue(data["first_message_sent"])
            self.assertFalse(data["needs_role_prefix"])
            self.assertEqual(data["trust_enters_sent"], 0)
            key_calls = [c for c in read_hc_calls(log_file) if c and c[0] == "keys"]
            self.assertEqual(key_calls, [])

    def test_trust_dialog_exceeds_max_enters_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {"hidden_finished": 0, "terminals": []},
                "run_stdout": "t92 started; first message NOT sent",
                "get_steps": [
                    {
                        "address": "t92",
                        "status": {"app": "antigravity", "state": "blocked", "kind": "permission"},
                        "first_message": {"sent": False},
                    }
                ],
                "read_steps": [self.TRUST_SCREEN],
            }
            hc_bin, log_file = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "rd-gemini",
                    "--cwd",
                    str(tmp_path),
                    "--max-trust-enters",
                    "2",
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 1)
            data = json.loads(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertEqual(data["trust_enters_sent"], 2)
            self.assertEqual(data["reason"], "TRUST_DIALOG_MAX_RETRIES")
            key_calls = [c for c in read_hc_calls(log_file) if c and c[0] == "keys"]
            self.assertEqual(len(key_calls), 2)

    def test_unknown_blocked_refuses_keys(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {"hidden_finished": 0, "terminals": []},
                "run_stdout": "t93 started; first message NOT sent",
                "get_steps": [
                    {
                        "address": "t93",
                        "status": "blocked",
                        "first_message": {"sent": False},
                    }
                ],
                "read_steps": ["Unexpected modal prompt: Continue? [y/N]\n"],
            }
            hc_bin, log_file = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "rd-gemini",
                    "--cwd",
                    str(tmp_path),
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 1)
            data = json.loads(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertEqual(data["reason"], "BLOCKED_UNKNOWN")
            self.assertEqual(data["trust_enters_sent"], 0)
            key_calls = [c for c in read_hc_calls(log_file) if c and c[0] == "keys"]
            self.assertEqual(key_calls, [])

    def test_single_rd_conflict_detected_by_template_field(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {
                    "hidden_finished": 0,
                    "terminals": [
                        {
                            "address": "t24",
                            "name": "worker-custom",
                            "template": "rd-gemini",
                            "state": "live",
                            "status": "idle",
                        }
                    ],
                }
            }
            hc_bin, log_file = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "rd-gemini",
                    "--cwd",
                    str(tmp_path),
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 1)
            data = json.loads(proc.stdout)
            self.assertEqual(data["reason"], "SINGLE_RD_CONFLICT")
            self.assertEqual(read_hc_calls(log_file), [["ls"]])

    def test_permission_approve_edit_with_auto_mode_returns_unsafe_dialog(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {"hidden_finished": 0, "terminals": []},
                "run_stdout": "t94 started; first message NOT sent",
                "get_steps": [
                    {
                        "address": "t94",
                        "status": {
                            "app": "antigravity",
                            "state": "blocked",
                            "kind": "permission",
                            "msg": "Approve Edit: Write: /tmp/x",
                        },
                        "first_message": {"sent": False},
                    }
                ],
                "read_steps": ["Auto mode: enabled\nWaiting for confirmation...\n"],
            }
            hc_bin, log_file = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "rd-gemini",
                    "--cwd",
                    str(tmp_path),
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 1)
            data = json.loads(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertEqual(data["reason"], "BLOCKED_UNSAFE_DIALOG")
            self.assertFalse(data["needs_force_send"])
            self.assertEqual(data["trust_enters_sent"], 0)
            key_calls = [c for c in read_hc_calls(log_file) if c and c[0] == "keys"]
            self.assertEqual(key_calls, [])

    def test_permission_custom_action_with_auto_mode_returns_blocked_unknown(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            scenario = {
                "ls": {"hidden_finished": 0, "terminals": []},
                "run_stdout": "t95 started; first message NOT sent",
                "get_steps": [
                    {
                        "address": "t95",
                        "status": {
                            "app": "antigravity",
                            "state": "blocked",
                            "kind": "permission",
                            "msg": "Confirm custom action",
                        },
                        "first_message": {"sent": False},
                    }
                ],
                "read_steps": ["Auto mode: enabled\nConfirm custom action\n"],
            }
            hc_bin, log_file = create_fake_hc(tmp_path, scenario)
            proc = run_helper(
                [
                    "launch",
                    "--name",
                    "rd-gemini",
                    "--cwd",
                    str(tmp_path),
                    "--hc-bin",
                    str(hc_bin),
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 1)
            data = json.loads(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertEqual(data["reason"], "BLOCKED_UNKNOWN")
            self.assertFalse(data["needs_force_send"])
            self.assertEqual(data["trust_enters_sent"], 0)
            key_calls = [c for c in read_hc_calls(log_file) if c and c[0] == "keys"]
            self.assertEqual(key_calls, [])


class TestAudit(unittest.TestCase):
    def test_readonly_and_allow_mutually_exclusive(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / "repo"
            init_temp_git_repo(repo)
            proc = run_helper(
                ["audit", "--repo", str(repo), "--readonly", "--allow", "README.md", "--no-hooks"]
            )
            self.assertEqual(proc.returncode, 2)
            self.assertIn("mutually exclusive", proc.stderr.lower())

    def test_allow_path_traversal_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / "repo"
            init_temp_git_repo(repo)
            for bad_allow in ("../secret.txt", "scripts/../../etc/passwd", "/etc/hosts"):
                with self.subTest(bad_allow=bad_allow):
                    proc = run_helper(
                        ["audit", "--repo", str(repo), "--allow", bad_allow, "--no-hooks"]
                    )
                    self.assertEqual(proc.returncode, 2)

    def test_readonly_pass_and_fail(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / "repo"
            head = init_temp_git_repo(repo)

            # Clean repo passes
            proc = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--base-head",
                    head,
                    "--base-stash-count",
                    "0",
                    "--readonly",
                    "--no-hooks",
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            data = json.loads(proc.stdout)
            self.assertTrue(data["ok"])
            self.assertTrue(data["head_match"])
            self.assertTrue(data["stash_match"])
            self.assertEqual(data["changed_files"], [])
            self.assertEqual(data["out_of_scope"], [])

            # Untracked file fails readonly
            (repo / "sneaky.txt").write_text("oops\n", encoding="utf-8")
            proc2 = run_helper(
                ["audit", "--repo", str(repo), "--readonly", "--no-hooks", "--json"]
            )
            self.assertEqual(proc2.returncode, 1)
            data2 = json.loads(proc2.stdout)
            self.assertFalse(data2["ok"])
            self.assertEqual(data2["out_of_scope"], ["sneaky.txt"])
            self.assertTrue(data2["violations"])

    def test_allow_exact_dir_prefix_chinese_spaces_and_rename(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / "repo"
            init_temp_git_repo(repo)

            (repo / "docs").mkdir()
            (repo / "docs" / "中文 報告.md").write_text("# 報告\n", encoding="utf-8")
            (repo / "docs_other").mkdir()
            (repo / "docs_other" / "leak.md").write_text("leak\n", encoding="utf-8")

            # docs/ allows docs/中文 報告.md, does NOT allow docs_other/leak.md
            proc = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--allow",
                    "./docs/sub/../",
                    "--no-hooks",
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 1)
            data = json.loads(proc.stdout)
            self.assertFalse(data["ok"])
            self.assertIn("docs/中文 報告.md", data["changed_files"])
            self.assertEqual(data["out_of_scope"], ["docs_other/leak.md"])

            # Remove out-of-scope file, now passes
            (repo / "docs_other" / "leak.md").unlink()
            proc_ok = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--allow",
                    "docs/",
                    "--no-hooks",
                    "--json",
                ]
            )
            self.assertEqual(proc_ok.returncode, 0, proc_ok.stderr)
            data_ok = json.loads(proc_ok.stdout)
            self.assertTrue(data_ok["ok"])
            self.assertEqual(data_ok["out_of_scope"], [])

            # Test staged rename: git mv README.md docs/moved.md
            subprocess.run(
                ["git", "-C", str(repo), "mv", "README.md", "docs/moved.md"],
                check=True,
                capture_output=True,
            )
            proc_rename_fail = run_helper(
                ["audit", "--repo", str(repo), "--allow", "docs/", "--no-hooks", "--json"]
            )
            self.assertEqual(proc_rename_fail.returncode, 1)
            data_rf = json.loads(proc_rename_fail.stdout)
            self.assertIn("README.md", data_rf["out_of_scope"])
            self.assertIn("docs/moved.md", data_rf["changed_files"])

            proc_rename_ok = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--allow",
                    "docs/",
                    "README.md",
                    "--no-hooks",
                    "--json",
                ]
            )
            self.assertEqual(proc_rename_ok.returncode, 0, proc_rename_ok.stderr)

    def test_head_and_stash_change_detected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / "repo"
            base_head = init_temp_git_repo(repo)

            # Create a new commit -> HEAD mismatch
            (repo / "README.md").write_text("# Changed\n", encoding="utf-8")
            subprocess.run(["git", "-C", str(repo), "add", "README.md"], check=True, capture_output=True)
            subprocess.run(
                ["git", "-C", str(repo), "commit", "-m", "Unauthorized commit"],
                check=True,
                capture_output=True,
            )
            proc_head = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--base-head",
                    base_head,
                    "--no-hooks",
                    "--json",
                ]
            )
            self.assertEqual(proc_head.returncode, 1)
            data_head = json.loads(proc_head.stdout)
            self.assertFalse(data_head["ok"])
            self.assertFalse(data_head["head_match"])

            # Create a stash -> stash count mismatch
            new_head = data_head["head"]
            (repo / "README.md").write_text("# Stashed\n", encoding="utf-8")
            subprocess.run(["git", "-C", str(repo), "stash", "push", "-m", "sneaky"], check=True, capture_output=True)
            proc_stash = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--base-head",
                    new_head,
                    "--base-stash-count",
                    "0",
                    "--no-hooks",
                    "--json",
                ]
            )
            self.assertEqual(proc_stash.returncode, 1)
            data_stash = json.loads(proc_stash.stdout)
            self.assertFalse(data_stash["ok"])
            self.assertTrue(data_stash["head_match"])
            self.assertEqual(data_stash["stash_count"], 1)
            self.assertFalse(data_stash["stash_match"])

    def test_hooks_pass_fail_and_skipped(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            repo = tmp_path / "repo"
            init_temp_git_repo(repo)

            (repo / "code.py").write_text("print('ok')\n", encoding="utf-8")
            (repo / "doc.md").write_text("BAD_VOCAB\n", encoding="utf-8")

            # Fake unicode script: fails if filename is bad.py, passes otherwise
            uni_js = tmp_path / "check_uni.js"
            uni_js.write_text(
                "const f = process.argv[2] || '';\n"
                "if (f.includes('bad_uni')) { console.error('bad unicode'); process.exit(1); }\n"
                "process.exit(0);\n",
                encoding="utf-8",
            )
            # Fake ja-vocab script: fails if file contains BAD_VOCAB
            ja_sh = tmp_path / "check_ja.sh"
            ja_sh.write_text(
                "#!/usr/bin/env bash\n"
                "if grep -q 'BAD_VOCAB' \"$1\"; then echo 'ja vocab found' >&2; exit 1; fi\n"
                "exit 0\n",
                encoding="utf-8",
            )

            # ja-vocab fails on doc.md, does not run on code.py
            proc_fail = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--allow",
                    "code.py",
                    "doc.md",
                    "--unicode-script",
                    str(uni_js),
                    "--ja-vocab-script",
                    str(ja_sh),
                    "--json",
                ]
            )
            self.assertEqual(proc_fail.returncode, 1)
            data_fail = json.loads(proc_fail.stdout)
            self.assertFalse(data_fail["ok"])
            ja_results = [h for h in data_fail["hook_results"] if h["hook"] == "ja-vocab"]
            self.assertEqual(len(ja_results), 1)
            self.assertEqual(ja_results[0]["file"], "doc.md")
            self.assertEqual(ja_results[0]["status"], "failed")

            # Fix doc.md -> all hooks pass
            (repo / "doc.md").write_text("clean text\n", encoding="utf-8")
            proc_pass = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--allow",
                    "code.py",
                    "doc.md",
                    "--unicode-script",
                    str(uni_js),
                    "--ja-vocab-script",
                    str(ja_sh),
                    "--json",
                ]
            )
            self.assertEqual(proc_pass.returncode, 0, proc_pass.stderr)
            data_pass = json.loads(proc_pass.stdout)
            self.assertTrue(data_pass["ok"])

            # Unicode safety hook failure triggers exit 1
            (repo / "bad_uni.py").write_text("x = 1\n", encoding="utf-8")
            proc_uni_fail = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--allow",
                    "code.py",
                    "doc.md",
                    "bad_uni.py",
                    "--unicode-script",
                    str(uni_js),
                    "--ja-vocab-script",
                    str(ja_sh),
                    "--json",
                ]
            )
            self.assertEqual(proc_uni_fail.returncode, 1)
            data_uf = json.loads(proc_uni_fail.stdout)
            self.assertFalse(data_uf["ok"])
            uni_failed = [
                h
                for h in data_uf["hook_results"]
                if h["hook"] == "unicode-safety" and h["status"] == "failed"
            ]
            self.assertEqual(len(uni_failed), 1)
            self.assertEqual(uni_failed[0]["file"], "bad_uni.py")
            (repo / "bad_uni.py").unlink()

            # Missing hook scripts -> skipped and exit 0
            proc_skip = run_helper(
                [
                    "audit",
                    "--repo",
                    str(repo),
                    "--allow",
                    "code.py",
                    "doc.md",
                    "--unicode-script",
                    str(tmp_path / "missing.js"),
                    "--ja-vocab-script",
                    str(tmp_path / "missing.sh"),
                    "--json",
                ]
            )
            self.assertEqual(proc_skip.returncode, 0, proc_skip.stderr)
            data_skip = json.loads(proc_skip.stdout)
            self.assertTrue(data_skip["ok"])
            statuses = {h["hook"]: h["status"] for h in data_skip["hook_results"]}
            self.assertEqual(statuses, {"unicode-safety": "skipped", "ja-vocab": "skipped"})

    def test_audit_works_inside_git_worktree(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            main_repo = tmp_path / "main_repo"
            wt_dir = tmp_path / "wt_rd"
            base_head = init_temp_git_repo(main_repo)

            subprocess.run(
                ["git", "-C", str(main_repo), "worktree", "add", "-b", "wt-branch", str(wt_dir)],
                check=True,
                capture_output=True,
            )
            (wt_dir / "allowed.py").write_text("x = 1\n", encoding="utf-8")

            proc = run_helper(
                [
                    "audit",
                    "--repo",
                    str(wt_dir),
                    "--base-head",
                    base_head,
                    "--base-stash-count",
                    "0",
                    "--allow",
                    "allowed.py",
                    "--no-hooks",
                    "--json",
                ]
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            data = json.loads(proc.stdout)
            self.assertTrue(data["ok"])
            self.assertTrue(data["head_match"])
            self.assertEqual(data["changed_files"], ["allowed.py"])

    def test_audit_from_subdirectory_runs_hooks_and_reports_violation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            repo = tmp_path / "repo"
            init_temp_git_repo(repo)

            sub_dir = repo / "nested" / "sub"
            sub_dir.mkdir(parents=True)
            (sub_dir / "note.md").write_text("BAD_VOCAB\n", encoding="utf-8")
            (repo / "top.py").write_text("x = 1\n", encoding="utf-8")

            uni_js = tmp_path / "check_uni.js"
            uni_js.write_text("process.exit(0);\n", encoding="utf-8")
            ja_sh = tmp_path / "check_ja.sh"
            ja_sh.write_text(
                "#!/usr/bin/env bash\n"
                "if grep -q 'BAD_VOCAB' \"$1\"; then echo 'ja vocab found' >&2; exit 1; fi\n"
                "exit 0\n",
                encoding="utf-8",
            )

            proc_fail = run_helper(
                [
                    "audit",
                    "--repo",
                    str(sub_dir),
                    "--allow",
                    "nested/",
                    "top.py",
                    "--unicode-script",
                    str(uni_js),
                    "--ja-vocab-script",
                    str(ja_sh),
                    "--json",
                ]
            )
            self.assertEqual(proc_fail.returncode, 1)
            data_fail = json.loads(proc_fail.stdout)
            self.assertFalse(data_fail["ok"])
            uni_files = sorted(
                h["file"] for h in data_fail["hook_results"] if h["hook"] == "unicode-safety"
            )
            self.assertEqual(uni_files, ["nested/sub/note.md", "top.py"])
            ja_results = [h for h in data_fail["hook_results"] if h["hook"] == "ja-vocab"]
            self.assertEqual(len(ja_results), 1)
            self.assertEqual(ja_results[0]["file"], "nested/sub/note.md")
            self.assertEqual(ja_results[0]["status"], "failed")
            self.assertTrue(any("ja-vocab" in v for v in data_fail["violations"]))

            # Fix note.md -> hooks run from subdirectory and pass
            (sub_dir / "note.md").write_text("clean content\n", encoding="utf-8")
            proc_pass = run_helper(
                [
                    "audit",
                    "--repo",
                    str(sub_dir),
                    "--allow",
                    "nested/",
                    "top.py",
                    "--unicode-script",
                    str(uni_js),
                    "--ja-vocab-script",
                    str(ja_sh),
                    "--json",
                ]
            )
            self.assertEqual(proc_pass.returncode, 0, proc_pass.stderr)
            data_pass = json.loads(proc_pass.stdout)
            self.assertTrue(data_pass["ok"])
            self.assertEqual(len(data_pass["hook_results"]), 3)


if __name__ == "__main__":
    unittest.main()
