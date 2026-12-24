#!/bin/bash
# measurement-guard.sh
#
# Claude Code PostToolUse hook (Bash)
# 掃 Bash 指令輸出，抓量測陷阱模式（AI 自欺的高風險行為）
#
# 觸發時機：Bash 指令執行後
# 行為：
#   - 輸出含「管線後讀 $?」→ 警告（$? 是管線最後一段的退出碼，不是指令本身的）
#   - 輸出含「短接 echo 合格」→ 警告（用 || echo "ok" 隱藏失敗）
#   - 模式 3（tail）已於 2026-11-28 依維護者裁決移除：行數不是陷阱本身；
#     退出碼被掩蓋已由模式 1 的 $?／tee 規則涵蓋。
#   - 輸出含「grep -q 當判定卻無後續驗證」→ 警告
#   - 其他情境 → 靜默放行
#
# 安裝：在 ~/.claude/settings.json 的 hooks.PostToolUse 註冊
#   {
#     "hooks": {
#       "PostToolUse": [
#         {
#           "matcher": "Bash",
#           "hooks": [{"type": "command", "command": "~/.claude/scripts/measurement-guard.sh"}]
#         }
#       ]
#     }
#   }
#
# 相依：bash、grep、python3（macOS 內建）
#
# 版本：1.1.0（2026-11-28，T-030 子句解析與誤報收斂）
# 背景：skills-hooks-guide.html 提及 measurement-guard「重建當天就攔了 AI 兩次」
# 依據：對齊指南的 14 個 hook 之一

set -u

# ────────────────────────────────────────
# 0. 讀取 hook 輸入（stdin JSON）
#    T-083 重構：改用 lib/stdin_parser.py 共用模組
# ────────────────────────────────────────
source "$(dirname "${BASH_SOURCE[0]}")/lib/paths.sh"

# 共用：讀整包 JSON
INPUT="$(read_stdin_cached)"

# ponytail: stdlib: re / shlex 處理規則與命令詞 | upgrade if: 需要完整 shell AST
CHECK_CODE="$(cat <<'PYCODE'
import io
import json
import re
import shlex
import sys

sys.path.insert(0, sys.argv[1])
from stdin_parser import get_tool_response_output


def strip_heredocs(command):
    """保留宣告行，依宣告順序消耗 heredoc 內文與結束行。"""
    result, pending = [], []
    quote = None
    arithmetic_depth = 0
    for line in command.splitlines(keepends=True):
        if pending:
            delimiter, strip_tabs = pending[0]
            end = line.rstrip('\n')
            if (end.lstrip('\t') if strip_tabs else end) == delimiter:
                pending.pop(0)
            continue
        result.append(line)
        i = 0
        while i < len(line):
            char = line[i]
            # 算術展開與算術命令中的 << 是位移；括號深度包含巢狀運算。
            if arithmetic_depth:
                arithmetic_depth += (char == '(') - (char == ')')
                i += 1
                continue
            if char == '\\' and quote != "'":
                if quote is None or (i + 1 < len(line) and line[i + 1] in '$`"\\\n'):
                    i += 2
                    continue
            if char in "\"'" and (quote is None or quote == char):
                quote = None if quote else char
                i += 1
                continue
            if quote is None:
                if line.startswith('$((', i) or line.startswith('((', i):
                    arithmetic_depth = 2
                    i += 3 if line.startswith('$((', i) else 2
                    continue
                if char == '#' and (i == 0 or line[i - 1] in ' \t;|&()'):
                    break
                if line.startswith('<<<', i):
                    i += 3  # here-string 不是 heredoc。
                    continue
                if line.startswith('<<', i):
                    i += 2
                    strip_tabs = line[i:i + 1] == '-'
                    i += int(strip_tabs)
                    while i < len(line) and line[i] in ' \t':
                        i += 1
                    start, word_quote = i, None
                    while i < len(line):
                        char = line[i]
                        if char == '\\' and word_quote != "'":
                            if word_quote is None or (i + 1 < len(line) and line[i + 1] in '$`"\\\n'):
                                i += 2
                                continue
                        if char in "\"'" and (word_quote is None or word_quote == char):
                            word_quote = None if word_quote else char
                        elif word_quote is None and char in ' \t\n;|&<>()':
                            break
                        i += 1
                    words = shlex.split(line[start:i])
                    if len(words) != 1:
                        raise ValueError('heredoc 缺少結束標記')
                    if re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', words[0]):
                        pending.append((words[0], strip_tabs))
                    continue
            i += 1
    # 比照 Bash：EOF 前未遇結束標記，剩餘內容仍全部屬於 heredoc。
    return ''.join(result)


def clauses(command):
    """保留原始子句、遮罩引號／跳脫字元，另記錄有效的退出碼讀取。"""
    result = []
    raw, masked = [], []
    quote = None
    substitutions = []
    status = False
    i = 0
    while i < len(command):
        char = command[i]
        if char == "\\" and quote != "'":
            # 雙引號內反斜線只跳脫 shell 特定字元。
            if i + 1 < len(command) and (quote is None or command[i + 1] in '$`"\\\n'):
                raw.extend(command[i:i + 2])
                masked.extend('  ')
                i += 2
                continue
        # 命令替換有自己的引號與括號範圍；保留單一管線供模式 1 檢查。
        if quote != "'" and command.startswith('$(', i):
            substitutions.append([')', quote, 1])
            quote = None
            raw.extend('$(')
            masked.extend('  ')
            i += 2
            continue
        if quote != "'" and char == '`':
            if substitutions and substitutions[-1][0] == '`':
                _, quote, _ = substitutions.pop()
            else:
                substitutions.append(['`', quote, 0])
                quote = None
            raw.append(char)
            masked.append(' ')
            i += 1
            continue
        if substitutions and substitutions[-1][0] == ')' and quote is None:
            if char == '(':
                substitutions[-1][2] += 1
            elif char == ')':
                substitutions[-1][2] -= 1
                if substitutions[-1][2] == 0:
                    _, quote, _ = substitutions.pop()
                    raw.append(char)
                    masked.append(' ')
                    i += 1
                    continue
        if char in "\"'" and (quote is None or quote == char):
            quote = None if quote else char
            raw.append(char)
            masked.append(' ')
            i += 1
            continue
        if not substitutions and quote != "'" and (command.startswith('$?', i) or command.startswith('${?}', i)):
            status = True
        if quote is None:
            operator = next((op for op in ('&&', '||', ';', '\n') if command.startswith(op, i)), None)
            if operator:
                if substitutions:
                    raw.extend(operator)
                    masked.extend(' ' * len(operator))
                    i += len(operator)
                    continue
                result.append((''.join(raw), ''.join(masked), status, operator))
                raw, masked, status = [], [], False
                i += len(operator)
                continue
        raw.append(char)
        masked.append(char if quote is None else ' ')
        i += 1
    if quote:
        raise ValueError('未閉合的 shell 引號')
    if substitutions:
        raise ValueError('未閉合的命令替換')
    result.append((''.join(raw), ''.join(masked), status, ''))
    return result


def defensive(raw):
    """只豁免當前子句的主命令，避免前面的 diff 掩蓋後面的測試。"""
    lexer = shlex.shlex(raw, posix=True, punctuation_chars='(){}')
    lexer.whitespace_split = True
    lexer.commenters = ''
    words = list(lexer)
    prefixes = ('do', 'then', 'else', 'elif', 'if', 'while', 'until', '!', '{', '(')
    while words:
        if words[0] == 'time':
            words = words[1:]
            if words[:1] == ['-p']:
                words = words[1:]
        elif words[0] in prefixes or re.match(r'^[A-Za-z_][A-Za-z0-9_]*\+?=', words[0]):
            words = words[1:]
        else:
            break
    if not words:
        return False
    if words[0] in ('diff', 'cmp', 'rm', 'rmdir', 'kill', 'pkill', 'umount',
                    'ls', 'lsof', 'which'):
        return True
    if words[:2] == ['command', '-v']:
        return True
    if words[0] == 'git':
        words = words[1:]
        while words and words[0] in ('-C', '-c', '--git-dir', '--work-tree'):
            words = words[2:]
        return words[:2] == ['branch', '-D'] or words[:1] == ['checkout']
    return False


def inspect(data, output):
    command = data.get('tool_input', {}).get('command', '')
    if not isinstance(command, str):
        raise ValueError('command 必須是字串')
    if not command:
        return
    original_command = command
    command = strip_heredocs(command)
    parts = clauses(command)
    # 必須是實際 set 命令，訊息中的 pipefail 不算啟用。
    pipefail = any(re.match(r'^\s*set\s+(?:-[a-zA-Z]+\s+)*-?[a-zA-Z]*o\s+pipefail(?:\s|$)', mask)
                   for _, mask, _, _ in parts)
    traps = []
    for index, (raw, mask, status, operator) in enumerate(parts):
        if not pipefail and (re.search(r'\|&?\s*tee(?:\s|$)', mask)
                             or (status and index > 0 and '|' in parts[index - 1][1])):
            traps.append('管線後讀 $?／tee 隱藏退出碼')
        if operator == '||' and index + 1 < len(parts):
            if re.match(r'^\s*(?:echo|true|yes|:)(?:\s|$)', parts[index + 1][1]) and not defensive(raw):
                traps.append('短接 echo 合格')
    masked = ''.join(mask + op for _, mask, _, op in parts)
    if re.search(r'grep\s+-q.*&&', masked) and not re.search(r'grep\s+-q.*\|\|', masked):
        traps.append('grep -q 當判定無 fallback')
    # 模式 5 保留原本對命令／輸出文字的判斷，只在輸出非空時執行。
    if (output and re.search(r'(npm\s+test|pnpm\s+test|yarn\s+test|pytest|go\s+test)', command)
            and not re.search(r'(--silent|--json|--verbose|-v|--reporter)', command)
            and re.search(r'(passed|failed|ok|error)', output)
            and not re.search(r'(test result|tests? passed|[0-9]+ failed|tests run)', output, re.I)):
        traps.append('測試輸出無明確 assertion')
    if traps:
        print('⚠️ [measurement-guard] 偵測到量測陷阱\n'
              + '指令：' + original_command + '\n'
              + '模式：' + '、'.join(dict.fromkeys(traps)) + '\n'
              + '管線請設定 set -o pipefail；避免短接隱藏失敗。',
              file=sys.stderr)
        sys.exit(2)


try:
    text = sys.stdin.read()
    if text.strip():
        data = json.loads(text)
        sys.stdin = io.StringIO(text)
        inspect(data, get_tool_response_output())
except Exception as error:
    print('[measurement-guard] 解析失敗，無法確認量測安全：' + str(error), file=sys.stderr)
    sys.exit(2)
PYCODE
)"
# Python／匯入／解析失敗均不可靜默放行。
if printf '%s' "${INPUT}" | "${PYTHON_BIN}" -c "${CHECK_CODE}" "$(dirname "${BASH_SOURCE[0]}")/lib"; then
    exit 0
else
    echo '[measurement-guard] 檢查未通過，請檢視上述診斷。' >&2
    exit 2
fi
