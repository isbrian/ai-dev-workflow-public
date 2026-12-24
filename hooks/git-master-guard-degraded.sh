#!/bin/bash
# PreToolUse：主守衛缺席時擋下所有 git push／commit／merge，不推導分支。
# 相容 bash 3.2；無 Python／非法 JSON／缺 command 時一律 fail-closed。
set -u
INPUT="$(cat)"
# ponytail: stdlib: json 與 shlex 僅辨識結尾註解，不重寫分支政策 | upgrade if: 需完整 shell AST
python3 - "$INPUT" <<'PY'
import json
import re
import shlex
import sys

def strip_heredocs(text):
    """移除 heredoc 重導向與資料；保留後續命令及註解豁免邊界。"""
    out, pending, quote, escaped = [], [], '', False
    i = 0
    while i < len(text):
        c = text[i]
        if escaped:
            out.append(c)
            escaped = False
        elif c == '\\' and quote != "'":
            out.append(c)
            escaped = True
        elif quote:
            out.append(c)
            if c == quote:
                quote = ''
        elif c in "\"'":
            quote = c
            out.append(c)
        elif c == '#' and (i == 0 or text[i-1].isspace() or text[i-1] in ';&|()'):
            end = text.find('\n', i)
            if end < 0:
                out.append(text[i:])
                break
            out.append(text[i:end])
            i = end
            continue
        elif text.startswith('<<<', i):
            out.append('<<<')
            i += 3
            continue
        elif text.startswith('<<', i):
            i += 2
            tabs = i < len(text) and text[i] == '-'
            if tabs:
                i += 1
            while i < len(text) and text[i] in ' \t':
                i += 1
            word_start, word_quote, word_escape = i, '', False
            while i < len(text):
                w = text[i]
                if word_escape:
                    word_escape = False
                elif w == '\\' and word_quote != "'":
                    word_escape = True
                elif word_quote:
                    if w == word_quote:
                        word_quote = ''
                elif w in "\"'":
                    word_quote = w
                elif w.isspace() or w in ';&|()<>':
                    break
                i += 1
            words = shlex.split(text[word_start:i])
            if len(words) != 1:
                raise ValueError('heredoc 缺少分隔字')
            pending.append((words[0], tabs))
            out = [re.sub(r'(?<!\S)\d+$', '', ''.join(out)), ' ']
            continue
        elif c == '\n' and pending:
            out.append(c)
            i += 1
            for delimiter, tabs in pending:
                while i < len(text):
                    end = text.find('\n', i)
                    if end < 0:
                        end = len(text)
                    line = text[i:end]
                    i = min(end + 1, len(text))
                    if (line.lstrip('\t') if tabs else line) == delimiter:
                        break
            pending = []
            # 防止 header 註解在資料移除後被誤認為整條指令最後的豁免。
            out.append('# heredoc-data\n')
            continue
        else:
            out.append(c)
        i += 1
    return ''.join(out)


try:
    command = json.loads(sys.argv[1])['tool_input']['command']
    if not isinstance(command, str) or not command.strip():
        raise ValueError('missing command')
    command = strip_heredocs(command)
    lexer = shlex.shlex(command, posix=True, punctuation_chars=';&|()\n')
    lexer.whitespace_split = True
    lexer.commenters = ''
    quote, escape, allow = '', False, False
    i = 0
    while i < len(command):
        c = command[i]
        if escape:
            escape = False
        elif c == '\\' and quote != "'":
            escape = True
        elif quote:
            if c == quote:
                quote = ''
        elif c in "\"'":
            quote = c
        elif c == '#' and (i == 0 or command[i-1].isspace() or command[i-1] in ';&|()'):
            if command[i:].strip() == '# --allow-master':
                allow = True
            end = command.find('\n', i)
            if end < 0:
                break
            i = end
        i += 1
    if allow and not quote and not escape:
        sys.exit(0)
    # 降級刻意寬鬆：唯讀參數含 commit 也可能擋下；不實作第二份政策。
    try:
        tokens = list(lexer)
    except ValueError:
        tokens = []  # 解析不完整時，只對符合 Git 寫入 regex 的內容攔截。
    git = any(t == 'git' or t.endswith('/git') for t in tokens)
    # 包裝殼內的字串亦檢查，分隔符不需空白。
    git = git or bool(re.search(r'(^|[^\w-])(?:[^\s]*/)?git\s', command))
    if git and re.search(r'(^|[^\w-])(push|commit|merge)([^\w-]|$)', command):
        sys.exit(2)
except (ValueError, KeyError, TypeError, AttributeError):
    sys.exit(2)
PY
RESULT=$?
if [ "$RESULT" -ne 0 ]; then
  printf '%s\n' '🚫 [git-master-guard] 降級模式：無法確認安全，保守擋下 git 寫入操作' >&2
  exit 2
fi
exit 0
