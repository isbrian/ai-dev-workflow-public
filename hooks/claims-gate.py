#!/usr/bin/env python3
"""
claims-gate.py — 對話結束前掃 AI 最後 5 輪發言，抓「斷言無證據」的 AI 自欺行為

T-086 重構（2026-08-24）：改用 hook_runner.py 框架
原 claims-gate.sh 是 bash + python heredoc 混合，現改為純 python

行為（與原版一致）：
  - 讀 stdin JSON 取 transcript_path
  - 掃 transcript 最後 5 輪 assistant 訊息
  - 偵測斷言模式（"完成"、"測試通過"、"fixed" 等）
  - 若有斷言但對話中無對應的 tool 呼叫證據 → 警告
  - exit 0 放行（只警告，不擋）
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

# 確保可 import lib 模組
_SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(_SCRIPT_DIR / "lib"))

from hook_runner import BaseHook, EXIT_PASS  # noqa: E402

# 斷言模式（中英對照）
CLAIM_PATTERNS = [
    r"完成了",
    r"完成[。✅]",
    r"測試通過",
    r"沒問題",
    r"都對",
    r"沒錯",
    r"all good",
    r"all set",
    r"驗證通過",
    r"成功",
    r"已修復",
    r"fix(ed)?",
    r"test.*pass(ed)?",
    r"work(s|ed|ing)?( fine)?",
    r"no issue",
    r"looks good",
]

# 視為「有執行證據」的 tool
EVIDENCE_TOOLS = {"Bash", "Read", "Grep", "Glob"}


class ClaimsGateHook(BaseHook):
    name = "claims-gate"

    def handle(self, payload: dict) -> tuple[int, str]:
        transcript_path = self.get_field(payload, "transcript_path")

        # 沒 transcript → 靜默
        if not transcript_path or not Path(transcript_path).is_file():
            return EXIT_PASS, ""

        try:
            with open(transcript_path, encoding="utf-8") as f:
                lines = [json.loads(line) for line in f if line.strip()]
        except (OSError, json.JSONDecodeError) as e:
            self.log(f"transcript 解析失敗: {e}")
            return EXIT_PASS, ""

        # 收集所有 tool_use 名稱
        tool_calls: set[str] = set()
        for entry in lines:
            msg = entry.get("message", {})
            content = msg.get("content", [])
            if isinstance(content, list):
                for block in content:
                    if isinstance(block, dict) and block.get("type") == "tool_use":
                        tool_calls.add(block.get("name", ""))

        # 取最後 5 輪 assistant 訊息
        assistant_entries = [e for e in lines if e.get("type") == "assistant"][-5:]

        # 偵測斷言
        claims_found: list[dict] = []
        for entry in assistant_entries:
            msg = entry.get("message", {})
            content = msg.get("content", [])
            text_parts: list[str] = []
            if isinstance(content, list):
                for block in content:
                    if isinstance(block, dict) and block.get("type") == "text":
                        text_parts.append(block.get("text", ""))
            text = " ".join(text_parts)

            for pat in CLAIM_PATTERNS:
                m = re.search(pat, text, re.IGNORECASE)
                if m:
                    claims_found.append({
                        "pattern": pat,
                        "context": text[max(0, m.start() - 30):m.end() + 30],
                    })
                    break  # 同一訊息只算一次

        if not claims_found:
            return EXIT_PASS, ""

        # 判斷是否有對應的證據 tool
        has_evidence = bool(tool_calls & EVIDENCE_TOOLS)

        # 格式化輸出
        n_claims = len(claims_found)
        warn = (
            f"⚠️ [claims-gate] 偵測到 {n_claims} 個斷言"
            f"（{'有' if has_evidence else '無'}對應 tool 證據）\n"
            f"  建議：確認實際執行結果，補上 evidence"
        )
        return EXIT_PASS, warn


if __name__ == "__main__":
    sys.exit(ClaimsGateHook().run())
