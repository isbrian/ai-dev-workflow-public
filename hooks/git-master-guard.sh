#!/bin/bash
# PreToolUse[Bash]：逐次評估 git push／commit／merge；相容 bash 3.2。
# --commit-dirs 供同目錄的 PostToolUse hook 共用命令解析，不執行守衛政策。
set -u
INPUT="$(cat)"
# ponytail: stdlib: json、shlex 與 subprocess 解析及唯讀查詢 | upgrade if: 需完整 shell AST
python3 - "$INPUT" "${1:-guard}" <<'PY'
import datetime
import json
import os
import re
import shlex
import subprocess
import sys

MODE = sys.argv[2]


def strip_heredocs(text, mask=False):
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
            start = i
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
            if mask:
                out.append(' ' * (i - start))
            else:
                out = [re.sub(r'(?<!\S)\d+$', '', ''.join(out)), ' ']
            continue
        elif c == '\n' and pending:
            out.append(c)
            i += 1
            data_start = i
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
            if mask:
                out.append(re.sub(r'[^\n]', ' ', text[data_start:i]))
            else:
                out.append('# heredoc-data\n')
            continue
        else:
            out.append(c)
        i += 1
    return ''.join(out)


def substitution(text, start):
    """擷取靜態 command substitution；不執行 shell。"""
    backtick = text[start] == '`'
    i = start + (1 if backtick else 2)
    body_start, quote, escaped, depth = i, '', False, 1
    scan = text[:i] + strip_heredocs(text[i:], mask=True)
    while i < len(scan):
        c = scan[i]
        if escaped:
            escaped = False
        elif c == '\\' and quote != "'":
            escaped = True
        elif backtick and c == '`':
            return text[body_start:i], i + 1
        elif not backtick and quote != "'" and (c == '`' or scan.startswith('$(', i)):
            _, i = substitution(text, i)
            continue
        elif quote:
            if c == quote:
                quote = ''
        elif c in "\"'":
            quote = c
        elif not backtick and c == '(':
            depth += 1
        elif not backtick and c == ')':
            depth -= 1
            if depth == 0:
                return text[body_start:i], i + 1
        i += 1
    raise ValueError('command substitution 未閉合')


def redirection_end(text, start):
    """跳過重導向運算子與一個目的 word；保留目的 word 內會執行的替換。"""
    match = re.match(r'(?:<<<|<<-?|>>|<>|[<>]&|>\||[<>])', text[start:])
    i = start + len(match[0])
    while i < len(text) and text[i] in ' \t':
        i += 1
    quote, escaped, nested = '', False, []
    while i < len(text):
        c = text[i]
        if escaped:
            escaped = False
        elif c == '\\' and quote != "'":
            escaped = True
        elif quote != "'" and (c == '`' or text.startswith('$(', i)):
            body, i = substitution(text, i)
            nested.append(body)
            continue
        elif quote:
            if c == quote:
                quote = ''
        elif c in "\"'":
            quote = c
        elif c.isspace() or c in ';&|()<>':
            break
        i += 1
    if quote or escaped:
        raise ValueError('重導向引號未閉合')
    return i, nested


def segments(text):
    """在引號外切分；heredoc 內文先排除，重導向不當成 refspec。"""
    text = strip_heredocs(text)
    buf, quote, escaped = [], '', False
    i = 0
    while i < len(text):
        c = text[i]
        if escaped:
            buf.append(c)
            escaped = False
        elif c == '\\' and quote != "'":
            buf.append(c)
            escaped = True
        elif quote != "'" and (c == '`' or text.startswith('$(', i)):
            body, i = substitution(text, i)
            yield body, 'substitution', False
            buf.append('__substitution__')
            continue
        elif quote:
            buf.append(c)
            if c == quote:
                quote = ''
        elif c in "\"'":
            quote = c
            buf.append(c)
        elif c == '#' and (not buf or buf[-1].isspace()):
            end = text.find('\n', i)
            if end < 0:
                yield ''.join(buf), '', text[i:].strip() == '# --allow-master'
                return
            if text[i:end].strip() == '# --allow-master' and not text[end:].strip():
                yield ''.join(buf), '', True
                return
            yield ''.join(buf), '\n', False
            buf = []
            i = end
        elif c in '<>':
            # 只有獨立、未加引號的數字 word 是 fd；main2> 的 2 仍屬 refspec。
            raw = re.sub(r'(?<!\S)\d+$', '', ''.join(buf))
            buf = [raw, ' ']
            i, nested = redirection_end(text, i)
            for body in nested:
                yield body, 'substitution', False
            continue
        elif c in ';&|()\n':
            yield ''.join(buf), c, False
            buf = []
        else:
            buf.append(c)
        i += 1
    if quote or escaped:
        raise ValueError('shell 引號或跳脫未閉合')
    yield ''.join(buf), '', False


def path_at(value, cwd):
    return os.path.realpath(os.path.join(cwd, os.path.expanduser(value)))


def invocations(text, cwd, depth=0):
    if depth > 16:
        raise ValueError('包裝殼遞迴超過上限')
    stack = []
    for part, separator, _ in segments(text):
        if separator == 'substitution':
            yield from invocations(part, cwd, depth + 1)
            continue
        args = shlex.split(part, comments=False, posix=True)
        # 僅剝除實際命令前置詞，不把 echo／log 的字串當作可執行命令。
        while args:
            head = os.path.basename(args[0])
            if re.match(r'^[A-Za-z_][A-Za-z_0-9]*=', args[0]):
                args.pop(0)
            elif head in ('timeout', 'nice', 'sudo'):
                args.pop(0)
                valued = {
                    'timeout': ('-s', '--signal', '-k', '--kill-after'),
                    'nice': ('-n', '--adjustment'),
                    'sudo': ('-u', '--user', '-g', '--group', '-h', '--host',
                             '-p', '--prompt', '-C', '--close-from', '-T', '--command-timeout',
                             '-R', '--chroot', '-D', '--chdir', '-r', '--role', '-t', '--type'),
                }[head]
                while args and args[0].startswith('-'):
                    option = args.pop(0)
                    if option == '--':
                        break
                    if option in valued and args:
                        args.pop(0)
                    elif not option.startswith('--'):
                        # 短旗標可組合；帶值旗標後有字元即為附加值，否則吃下一個 word。
                        for offset, flag in enumerate(option[1:], 1):
                            if '-' + flag in valued:
                                if offset == len(option) - 1 and args:
                                    args.pop(0)
                                break
                if head == 'timeout' and args:
                    args.pop(0)  # duration
            elif head in ('command', 'exec', 'nohup', 'time', 'env', 'rtk'):
                args.pop(0)
                while args and (args[0].startswith('-') or args[0] == 'proxy'):
                    option = args.pop(0)
                    if option in ('-u', '--unset') and args:
                        args.pop(0)
            else:
                break
        if args:
            head = os.path.basename(args[0])
            if head == 'cd':
                dirs = [a for a in args[1:] if a != '--']
                cwd = path_at(dirs[0] if dirs else '~', cwd)
            elif head in ('bash', 'sh', 'zsh'):
                for index, arg in enumerate(args[1:], 1):
                    if arg.startswith('-') and 'c' in arg[1:]:
                        if index + 1 < len(args):
                            yield from invocations(args[index + 1], cwd, depth + 1)
                        break
            elif head == 'eval':
                cwd = yield from invocations(' '.join(args[1:]), cwd, depth + 1)
            elif head == 'git':
                repo, index = cwd, 1
                while index < len(args):
                    arg = args[index]
                    if arg in ('-C', '--work-tree'):
                        repo = path_at(args[index + 1], repo)
                        index += 2
                    elif arg.startswith('-C'):
                        repo = path_at(arg[2:], repo)
                        index += 1
                    elif arg.startswith('--work-tree='):
                        repo = path_at(arg.split('=', 1)[1], repo)
                        index += 1
                    elif arg in ('-c', '--git-dir', '--namespace', '--exec-path',
                                 '--super-prefix', '--config-env'):
                        index += 2
                    elif arg.startswith('-'):
                        index += 1
                    else:
                        if arg in ('push', 'commit', 'merge'):
                            yield repo, arg, args[index + 1:]
                        break
        if separator == '(':
            stack.append(cwd)
        elif separator == ')' and stack:
            cwd = stack.pop()
    return cwd


def git_read(repo, *args):
    try:
        result = subprocess.run(['git', '-C', repo, *args], text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                timeout=5)
        return result.stdout.strip() if result.returncode == 0 else None
    except (OSError, subprocess.TimeoutExpired):
        return None


def current_branch(repo):
    branch = git_read(repo, 'symbolic-ref', '--quiet', '--short', 'HEAD')
    if not branch:
        branch = git_read(repo, 'symbolic-ref', '--quiet', 'refs/remotes/origin/HEAD')
    return normalize(branch or '')


def normalize(ref):
    for prefix in ('refs/heads/', 'refs/remotes/origin/', 'origin/'):
        if ref.startswith(prefix):
            return ref[len(prefix):]
    return ref


def positional(args, valued):
    values, repo_given, all_refs = [], False, False
    index = 0
    while index < len(args):
        arg = args[index]
        if arg == '--':
            values.extend(args[index + 1:])
            break
        if arg in ('--all', '--mirror'):
            all_refs = True
        if arg in valued:
            if arg == '--repo':
                repo_given = True
            index += 2
            continue
        if arg.startswith('--repo='):
            repo_given = True
        if not arg.startswith('-'):
            values.append(arg)
        index += 1
    return values, repo_given, all_refs


def protected(repo, sub, args):
    agents = os.path.realpath(os.path.expanduser('~/.agents'))
    if repo == agents or repo.startswith(agents + os.sep):
        try:
            logdir = os.path.expanduser('~/.claude/state')
            os.makedirs(logdir, exist_ok=True)
            with open(os.path.join(logdir, 'git-master-guard-agents-exception.log'), 'a') as log:
                log.write('{}\t{}\t{}\n'.format(datetime.datetime.now(datetime.timezone.utc).isoformat(), repo, command))
        except OSError:
            pass
        return False
    if git_read(repo, 'remote') == '':
        return False
    if sub == 'commit':
        return current_branch(repo) in ('main', 'master')
    if sub == 'merge':
        refs, _, _ = positional(args, ('-m', '-s', '--strategy', '-X', '--strategy-option', '-S'))
        return current_branch(repo) in ('main', 'master') or any(
            normalize(ref) in ('main', 'master') for ref in refs)
    refs, repo_given, all_refs = positional(args, ('-o', '--push-option', '--repo', '--receive-pack', '--exec'))
    if all_refs:
        return True
    if not repo_given and refs:
        refs = refs[1:]
    if not refs:
        return current_branch(repo) in ('main', 'master')
    for ref in refs:
        target = normalize(ref.lstrip('+').split(':')[-1])
        if target in ('HEAD', '@'):
            target = current_branch(repo)
        if target in ('main', 'master'):
            return True
    return False


try:
    data = json.loads(sys.argv[1])
    tool = data.get('tool_input', {})
    command = tool.get('command', '')
    if not isinstance(command, str):
        raise ValueError('command 非字串')
    cwd = path_at(data.get('cwd') or tool.get('cwd') or os.getcwd(), os.getcwd())
except (ValueError, TypeError, AttributeError):
    sys.exit(3)

try:
    # 豁免只檢查最外層整條指令，包裝殼內的註解不能擴權。
    allow = any(allowed for _, _, allowed in segments(command))
    if MODE != '--commit-dirs' and allow:
        sys.exit(0)
    for repo, sub, args in invocations(command, cwd):
        if MODE == '--commit-dirs':
            if sub == 'commit':
                print(repo)
        elif protected(repo, sub, args):
            print('🚫 [git-master-guard] 攔截 master/main 分支操作：{} ({})\n'
                  '請使用 feature branch；緊急豁免須在整條指令結尾加 # --allow-master'.format(sub, repo), file=sys.stderr)
            sys.exit(2)
except (ValueError, IndexError, RecursionError) as exc:
    if MODE == '--commit-dirs':
        sys.exit(0)
    print('🚫 [git-master-guard] 無法靜態解析，保守攔截：{}'.format(exc), file=sys.stderr)
    sys.exit(2)
PY
RESULT=$?
case "$RESULT" in
  0|2) exit "$RESULT" ;;
esac
# 無 Python／非法 JSON：保留唯讀放行，Git 寫入以寬鬆 regex fail-closed。
# 全域旗標可帶值；路徑、括號、相鄰分隔符與 JSON 尾端引號皆須涵蓋。
if printf '%s' "$INPUT" | grep -qE '(^|[^[:alnum:]_-])([^[:space:]]*/)?git[[:space:]]+.*(push|commit|merge)([^[:alnum:]_-]|$)'; then
  printf '%s\n' '🚫 [git-master-guard] 無法解析 hook payload，保守擋下 git 寫入操作' >&2
  exit 2
fi
exit 0
