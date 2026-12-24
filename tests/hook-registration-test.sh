#!/usr/bin/env bash
# T-028：所有設定、腳本與部署操作均限制在 mktemp 建立的 HOME／fixture。
set -uo pipefail
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SANDBOX="$(mktemp -d)" || exit 1
trap 'rm -rf -- "${SANDBOX}"' EXIT
FIXTURE="${SANDBOX}/repo"
TEST_HOME="${SANDBOX}/home"
mkdir -p "${FIXTURE}/scripts" "${FIXTURE}/bootstrap" "${TEST_HOME}" || exit 1
cp "${REPO_ROOT}/scripts/verify-environment.sh" "${FIXTURE}/scripts/" || exit 1
cp "${REPO_ROOT}/bootstrap/install.sh" "${FIXTURE}/bootstrap/" || exit 1
pass=0
fail=0
ok() { echo "  PASS: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
run_verify() { HOME="${TEST_HOME}" bash "${FIXTURE}/scripts/verify-environment.sh"; }
expect_verify() {
    local label="$1" expected="$2" marker="${3:-}" output status
    output="$(run_verify 2>&1)"; status=$?
    if [ "${status}" -eq "${expected}" ] && { [ -z "${marker}" ] || printf '%s\n' "${output}" | grep -Fq "${marker}"; }; then
        ok "${label}"
    else
        bad "${label}（exit=${status}，預期 ${expected} / ${marker}）"; echo "${output}"
    fi
}
# ponytail: stdlib: json/shlex 產生隔離設定 | upgrade if: 設定來源改為非 JSON
fixture_settings() {
    HOME="${TEST_HOME}" python3 - "$1" <<'PY'
import json, os, shlex, sys
from pathlib import Path
root = Path.home() / '.claude'
root.mkdir(exist_ok=True)
scripts = root / 'scripts with spaces'
scripts.mkdir(exist_ok=True)
rows = [
    ('PreToolUse', 'Bash', ['git-master-guard.sh', 'destructive-check.js']),
    ('PostToolUse', 'Bash', ['measurement-guard.sh', 'verify-check-hook.sh', 'context-monitor.sh']),
    ('PostToolUse', 'Write|Edit', ['ja-vocab-check-wrapper.sh', 'check-unicode-safety.js', 'context-monitor.sh']),
    ('Stop', None, ['claims-gate.sh']),
    ('SessionStart', 'startup|resume|clear', ['onboarding-auto-detect.sh']),
    ('SubagentStart', None, ['agent-model-note.sh']),
]
hooks = {}
mode = sys.argv[1]
for event, matcher, names in rows:
    group = {'hooks': []}
    if matcher is not None:
        group['matcher'] = matcher
    for name in names:
        target = scripts / name
        target.write_text('#!/bin/sh\nexit 0\n')
        target.chmod(0o755)
        if mode == 'missing' and name == 'git-master-guard.sh':
            continue
        group['hooks'].append({'type': 'command', 'command': shlex.quote(str(target)) + ' --label "ignored arg.sh"'})
    hooks.setdefault(event, []).append(group)
if mode == 'event':
    hooks['PostToolUse'].append({'matcher': 'Bash', 'hooks': [hooks['PreToolUse'][0]['hooks'].pop(0)]})
if mode in ('Read', 'BashSuffix', '[', '', '*', 'omitted'):
    if mode == 'omitted':
        hooks['PreToolUse'][0].pop('matcher')
    else:
        hooks['PreToolUse'][0]['matcher'] = mode
if mode == 'write-only':
    hooks['PostToolUse'][1]['matcher'] = 'Write'
if mode == 'stop-filtered':
    hooks['Stop'][0]['matcher'] = 'Read'
if mode == 'startup-suffix':
    hooks['SessionStart'][0]['matcher'] = 'startupSuffix'
if mode == 'subagent-filtered':
    hooks['SubagentStart'][0]['matcher'] = 'Read'
if mode == 'argument-only':
    hooks['PreToolUse'][0]['hooks'][0]['command'] = 'rtk hook claude --label /fake/git-master-guard.sh'
if mode == 'missing-path':
    (scripts / 'git-master-guard.sh').unlink()
if mode.startswith('interpreter-'):
    interpreter = mode.split('-')[1]
    name = 'destructive-check.js' if interpreter == 'node' else 'git-master-guard.sh'
    index = 1 if interpreter == 'node' else 0
    prefix = {'bash': '/bin/bash -eu', 'node': 'node --no-warnings'}.get(interpreter, interpreter + ' -u')
    hooks['PreToolUse'][0]['hooks'][index]['command'] = prefix + ' ' + shlex.quote(str(scripts / name)) + ' --label "ignored arg.sh"'
    # 直譯器只需要可讀取的腳本，不需要腳本有執行權限。
    (scripts / name).chmod(0o644)
    if mode.endswith('-missing'):
        (scripts / name).unlink()
if mode == 'not-executable':
    (scripts / 'git-master-guard.sh').chmod(0o644)
hooks['PreToolUse'][0]['hooks'].append({'type': 'command', 'command': 'rtk hook claude'})
(root / 'settings.json').write_text(json.dumps({'hooks': hooks, 'user_setting': 'preserve me'}))
PY
}

echo '== HR-1：未部署環境相容性 =='
expect_verify '空白 HOME 維持 exit 0' 0
mkdir -p "${TEST_HOME}/.claude" || exit 1
printf 'repos: []\n' > "${TEST_HOME}/.claude/workspace.yaml"
expect_verify '只有 workspace.yaml 維持 skip' 0
mkdir -p "${TEST_HOME}/.claude/scripts" || exit 1
expect_verify '已部署 scripts 缺設定時失敗' 1 '[E_SETTINGS_MISSING]'

echo '== HR-2：必要註冊、事件與 matcher =='
fixture_settings missing || exit 1
expect_verify '缺少必要腳本註冊' 1 '[E_HOOK_UNREGISTERED] PreToolUse[Bash] 缺少 git-master-guard.sh'
fixture_settings event || exit 1
expect_verify '掛錯事件' 1 '[E_HOOK_UNREGISTERED] PreToolUse[Bash] 缺少 git-master-guard.sh'
for matcher in Read BashSuffix '['; do
    fixture_settings "${matcher}" || exit 1
    expect_verify "錯誤／非完整比對／無效正規式：${matcher}" 1 '[E_HOOK_UNREGISTERED] PreToolUse[Bash]'
done
fixture_settings write-only || exit 1
expect_verify 'Write matcher 不涵蓋 Edit' 1 '[E_HOOK_UNREGISTERED] PostToolUse[Edit]'
fixture_settings stop-filtered || exit 1
expect_verify 'Stop 必須不限 matcher' 1 '[E_HOOK_UNREGISTERED] Stop[]'
fixture_settings startup-suffix || exit 1
expect_verify 'SessionStart matcher 也必須完整比對' 1 '[E_HOOK_UNREGISTERED] SessionStart[startup]'
fixture_settings subagent-filtered || exit 1
expect_verify 'SubagentStart 必須不限 matcher' 1 '[E_HOOK_UNREGISTERED] SubagentStart[]'
fixture_settings argument-only || exit 1
expect_verify '參數中的檔名不能充當可執行腳本' 1 '[E_HOOK_UNREGISTERED] PreToolUse[Bash] 缺少 git-master-guard.sh'
for matcher in '' '*' omitted complete; do
    fixture_settings "${matcher}" || exit 1
    expect_verify "完整契約與 wildcard（${matcher}）含引號路徑及參數" 0 'ok: SessionStart[startup]'
done
fixture_settings missing-path || exit 1
expect_verify '保留路徑存在性檢查' 1 '路徑不存在'
fixture_settings not-executable || exit 1
expect_verify '保留可執行權限檢查' 1 'not-executable:'
printf '{broken' > "${TEST_HOME}/.claude/settings.json"
expect_verify '損壞 JSON 不可通過' 1 '無法解析'

echo '== HR-2b：直譯器前綴 =='
for interpreter in node bash sh zsh python python3; do
    fixture_settings "interpreter-${interpreter}" || exit 1
    expect_verify "${interpreter} 前綴忽略選項、不要求腳本執行權限" 0 'ok: PreToolUse[Bash]'
done
for interpreter in node bash; do
    fixture_settings "interpreter-${interpreter}-missing" || exit 1
    expect_verify "${interpreter} 前綴腳本不存在" 1 'missing: PreToolUse →'
done

echo '== HR-3：部署檢查只警告、不改設定 =='
for mode in absent missing event Read BashSuffix write-only stop-filtered startup-suffix subagent-filtered argument-only complete interpreter-node interpreter-bash interpreter-sh interpreter-zsh interpreter-python interpreter-python3 interpreter-node-missing interpreter-bash-missing; do
    fixture_settings "${mode}" || exit 1
    if [ "${mode}" = absent ]; then
        rm "${TEST_HOME}/.claude/settings.json"
    else
        cp "${TEST_HOME}/.claude/settings.json" "${SANDBOX}/settings.before"
    fi
    output="$(HOME="${TEST_HOME}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; status=$?
    if [ "${status}" -eq 0 ]; then ok "部署退出碼不因註冊檢查改變（${mode}）"; else bad "部署 exit=${status}（${mode}）"; echo "${output}"; fi
    if [ "${mode}" = absent ]; then
        if [ ! -e "${TEST_HOME}/.claude/settings.json" ]; then ok '部署不建立 settings.json'; else bad '部署建立了 settings.json'; fi
    elif cmp -s "${TEST_HOME}/.claude/settings.json" "${SANDBOX}/settings.before"; then
        ok "部署不改寫 settings.json（${mode}）"
    else
        bad "部署改寫 settings.json（${mode}）"
    fi
    expected_event=PreToolUse
    case "${mode}" in
        write-only) expected_event=PostToolUse ;;
        stop-filtered) expected_event=Stop ;;
        startup-suffix) expected_event=SessionStart ;;
        subagent-filtered) expected_event=SubagentStart ;;
    esac
    if [ "${mode}" = interpreter-node-missing ] || [ "${mode}" = interpreter-bash-missing ]; then
        if printf '%s\n' "${output}" | grep -Fq 'missing: PreToolUse →' && printf '%s\n' "${output}" | grep -Fq '路徑不存在'; then
            ok "部署警告指出直譯器的腳本不存在（${mode}）"
        else
            bad "部署未警告直譯器腳本不存在（${mode}）"; echo "${output}"
        fi
    elif [ "${mode}" = complete ] || [[ "${mode}" = interpreter-* ]]; then
        if ! printf '%s\n' "${output}" | grep -Fq '警告：'; then ok "完整契約不誤報部署警告（${mode}）"; else bad "完整契約誤報部署警告（${mode}）"; echo "${output}"; fi
    elif printf '%s\n' "${output}" | grep -Fq '缺少以下護欄註冊' && printf '%s\n' "${output}" | grep -Fq "\"${expected_event}\""; then
        ok "缺漏部署警告包含可補齊 JSON（${mode}）"
    else
        bad "部署缺少警告或 JSON（${mode}）"; echo "${output}"
    fi
done

echo '== HR-4：兩個入口的必要契約一致性 =='
if HOME="${TEST_HOME}" python3 - "${FIXTURE}/scripts/verify-environment.sh" "${FIXTURE}/bootstrap/install.sh" <<'PY'
import ast, sys
from pathlib import Path

def contract(path):
    source = Path(path).read_text()
    start = source.index('required = [')
    tree = ast.parse(source[start:source.index('\npath', start)])
    required = ast.literal_eval(tree.body[0].value)
    helpers = [ast.dump(node) for node in tree.body if isinstance(node, ast.FunctionDef)]
    return required, helpers

assert contract(sys.argv[1]) == contract(sys.argv[2]), 'required 或 covers()/registrations() 在兩個入口不一致'
PY
then
    ok '兩個入口 required 清單與 covers()/registrations() 一致'
else
    bad '兩個入口必要契約不一致'
fi

echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
