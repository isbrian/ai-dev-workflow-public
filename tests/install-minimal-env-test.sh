#!/usr/bin/env bash
# T-071：只有 Claude Code 最小環境相容性測試（F1、F2、F3、F6、F7）。
# 所有安裝與驗證均在 mktemp 建立的隔離 HOME／fixture 執行，絕不碰真實 HOME。
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SANDBOX="$(mktemp -d)" || exit 1
trap 'rm -rf -- "${SANDBOX}"' EXIT

FIXTURE="${SANDBOX}/repo"
mkdir -p "${FIXTURE}/bootstrap" "${FIXTURE}/scripts/guards" "${FIXTURE}/rules" || exit 1
cp "${REPO_ROOT}/bootstrap/install.sh" "${FIXTURE}/bootstrap/" || exit 1
cp "${REPO_ROOT}/scripts/verify-environment.sh" "${FIXTURE}/scripts/" || exit 1
cp "${REPO_ROOT}/scripts/guards/git-clean-guard.sh" "${FIXTURE}/scripts/guards/" || exit 1
cp "${REPO_ROOT}/rules/CLAUDE.md" "${FIXTURE}/rules/" || exit 1
cp -R "${REPO_ROOT}/rules/modules" "${FIXTURE}/rules/modules" || exit 1
cp -R "${REPO_ROOT}/hooks" "${FIXTURE}/hooks" || exit 1
cp -R "${REPO_ROOT}/third_party" "${FIXTURE}/third_party" || exit 1

# 乾淨無 node / rtk 的系統 PATH；另備帶假 node 的 PATH 供有 node 情境使用。
NO_NODE_PATH="/usr/bin:/bin"
NODE_BIN_DIR="${SANDBOX}/node-bin"
mkdir -p "${NODE_BIN_DIR}" || exit 1
printf '#!/bin/sh\necho 20.0.0\n' > "${NODE_BIN_DIR}/node"
chmod +x "${NODE_BIN_DIR}/node"
WITH_NODE_PATH="${NODE_BIN_DIR}:${NO_NODE_PATH}"

pass=0
fail=0
ok() { echo "  PASS: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }

extract_suggested_json() {
  # ponytail: stdlib: python3 擷取 install.sh 輸出的建議 JSON 區塊 | upgrade if: install.sh 改用獨立 --print-json 參數
  python3 -c '
import json, sys
text = sys.stdin.read()
start_marker = "請取得使用者授權後，將下列 JSON 的缺漏項合併至既有 hooks（保留其他設定）：\n"
end_marker = "\n補齊後執行 ./scripts/verify-environment.sh"
if start_marker not in text or end_marker not in text:
    sys.exit(1)
raw = text.split(start_marker, 1)[1].split(end_marker, 1)[0]
data = json.loads(raw)
print(json.dumps(data, ensure_ascii=False))
'
}

echo '== (a) 無舊 repo → 不部署 git clean 墊片 =='
HOME_A="${SANDBOX}/home-a"
mkdir -p "${HOME_A}" || exit 1
out="$(HOME="${HOME_A}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && [ ! -e "${HOME_A}/.local/bin/git" ] \
   && printf '%s\n' "${out}" | grep -Fq '不部署 git clean 防護墊片'; then
  ok '無舊 repo 時 install.sh exit 0 且不部署墊片'
else
  bad "無舊 repo 行為異常（exit=${rc}）"; echo "${out}"
fi

# 邊界：.git 是普通檔案而非目錄，同樣不得部署墊片
HOME_A_FILE="${SANDBOX}/home-a-file"
mkdir -p "${HOME_A_FILE}/.claude/skills" || exit 1
printf 'gitdir: /fake\n' > "${HOME_A_FILE}/.claude/skills/.git"
out="$(HOME="${HOME_A_FILE}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && [ ! -e "${HOME_A_FILE}/.local/bin/git" ]; then
  ok '~/.claude/skills/.git 為檔案而非目錄時不部署墊片'
else
  bad ".git 為檔案時誤部署墊片（exit=${rc}）"; echo "${out}"
fi

echo '== (b) 有舊 repo → 部署 git clean 墊片且 verify 一致 =='
HOME_B="${SANDBOX}/home-b"
mkdir -p "${HOME_B}/.claude/skills/.git" || exit 1
out="$(HOME="${HOME_B}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && [ -x "${HOME_B}/.local/bin/git" ] \
   && cmp -s "${HOME_B}/.local/bin/git" "${FIXTURE}/scripts/guards/git-clean-guard.sh" \
   && printf '%s\n' "${out}" | grep -Fq '已部署 git clean 防護墊片'; then
  ok '有舊 repo 時部署墊片且內容一致'
else
  bad "有舊 repo 部署墊片失敗（exit=${rc}）"; echo "${out}"
fi

# 既有非墊片 ~/.local/bin/git 不被覆蓋
HOME_B_OCCUPIED="${SANDBOX}/home-b-occupied"
mkdir -p "${HOME_B_OCCUPIED}/.claude/skills/.git" "${HOME_B_OCCUPIED}/.local/bin" || exit 1
printf '#!/bin/sh\necho custom-git\n' > "${HOME_B_OCCUPIED}/.local/bin/git"
chmod +x "${HOME_B_OCCUPIED}/.local/bin/git"
out="$(HOME="${HOME_B_OCCUPIED}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && grep -Fq 'custom-git' "${HOME_B_OCCUPIED}/.local/bin/git" \
   && printf '%s\n' "${out}" | grep -Fq '已被其他檔案占用'; then
  ok '既有非墊片 ~/.local/bin/git 不被覆蓋'
else
  bad "既有檔案保護失效（exit=${rc}）"; echo "${out}"
fi

# 自訂 AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR：install 與 verify 條件一致
HOME_B_CUSTOM="${SANDBOX}/home-b-custom"
CUSTOM_LEGACY="${SANDBOX}/custom-legacy"
mkdir -p "${HOME_B_CUSTOM}" "${CUSTOM_LEGACY}/.git" || exit 1
out="$(HOME="${HOME_B_CUSTOM}" AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR="${CUSTOM_LEGACY}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && [ -x "${HOME_B_CUSTOM}/.local/bin/git" ]; then
  ok '自訂 AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR 存在 .git 目錄時部署墊片'
else
  bad "自訂 LEGACY_SKILLS_DIR 未部署墊片（exit=${rc}）"; echo "${out}"
fi
rm -f "${HOME_B_CUSTOM}/.local/bin/git"
out="$(HOME="${HOME_B_CUSTOM}" AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR="${CUSTOM_LEGACY}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/scripts/verify-environment.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 1 ] && printf '%s\n' "${out}" | grep -Fq 'missing: clean 防護墊片未部署'; then
  ok 'verify-environment.sh 讀 AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR 並回報缺少墊片'
else
  bad "verify-environment.sh 未依自訂 LEGACY_SKILLS_DIR 檢查（exit=${rc}）"; echo "${out}"
fi

echo '== (c) 無 node → install 排除 .js hook 並印警告；verify 對未註冊 .js hook skip 且 exit 0 =='
HOME_C="${SANDBOX}/home-c"
mkdir -p "${HOME_C}" || exit 1
out="$(HOME="${HOME_C}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && printf '%s\n' "${out}" | grep -Fq '警告：未偵測到 node，以下 hook 需要 Node.js，暫不建議註冊：destructive-check.js、check-unicode-safety.js'; then
  ok '無 node 時 install.sh exit 0 並印出 node hook 警告'
else
  bad "無 node 時 install.sh 輸出不符（exit=${rc}）"; echo "${out}"
fi

suggested_c="$(printf '%s\n' "${out}" | extract_suggested_json)"
if [ -n "${suggested_c}" ] && printf '%s' "${suggested_c}" | python3 -c '
import json, sys
data = json.load(sys.stdin)
cmds = [h["command"] for groups in data["hooks"].values() for g in groups for h in g["hooks"]]
assert not any("destructive-check.js" in c or "check-unicode-safety.js" in c for c in cmds), cmds
assert any("git-master-guard.sh" in c for c in cmds), cmds
assert any("claims-gate.sh" in c for c in cmds), cmds
'; then
  ok '無 node 時建議 JSON 不含 .js hook 但保留其他必要 hook'
else
  bad '無 node 時建議 JSON 內容不符'; echo "${suggested_c}"
fi

printf '%s\n' "${suggested_c}" > "${HOME_C}/.claude/settings.json"
out="$(HOME="${HOME_C}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/scripts/verify-environment.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && printf '%s\n' "${out}" | grep -Fq 'skip: [E_HOOK_UNREGISTERED 略過] PreToolUse[Bash] destructive-check.js 需要 Node.js，本機未安裝' \
   && printf '%s\n' "${out}" | grep -Fq 'skip: [E_HOOK_UNREGISTERED 略過] PostToolUse[Write] check-unicode-safety.js 需要 Node.js，本機未安裝' \
   && printf '%s\n' "${out}" | grep -Fq 'skip: [E_HOOK_UNREGISTERED 略過] PostToolUse[Edit] check-unicode-safety.js 需要 Node.js，本機未安裝' \
   && printf '%s\n' "${out}" | grep -Fq 'skip: usage-statusline 未安裝（選用）' \
   && printf '%s\n' "${out}" | grep -Fq 'skip: rtk 未安裝（選用）'; then
  ok '無 node 合併建議 JSON 後 verify-environment.sh exit 0（.js hook／第三方工具／rtk 皆 skip）'
else
  bad "無 node 驗證未通過（exit=${rc}）"; echo "${out}"
fi

# 已註冊 .js hook 但腳本遺失且無 node 時，仍須回報 missing 並 exit 1（不靜默）
HOME_C_REG="${SANDBOX}/home-c-reg"
mkdir -p "${HOME_C_REG}" || exit 1
cp -R "${HOME_C}/.claude" "${HOME_C_REG}/.claude" || exit 1
HOME="${HOME_C_REG}" python3 -c '
import json
from pathlib import Path
p = Path.home() / ".claude" / "settings.json"
d = json.loads(p.read_text(encoding="utf-8"))
d["hooks"].setdefault("PreToolUse", []).append({
    "matcher": "Bash",
    "hooks": [{"type": "command", "command": str(Path.home() / ".claude" / "scripts" / "nonexistent-node-hook.js")}],
})
p.write_text(json.dumps(d, ensure_ascii=False, indent=2), encoding="utf-8")
'
out="$(HOME="${HOME_C_REG}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/scripts/verify-environment.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 1 ] && printf '%s\n' "${out}" | grep -Fq '路徑不存在'; then
  ok '無 node 但已註冊不存在的 .js hook 時仍 exit 1（不靜默）'
else
  bad "無 node 已註冊斷鏈 .js hook 未失敗（exit=${rc}）"; echo "${out}"
fi

echo '== (d) 有 node → 建議 JSON 含 .js hook；合併後 verify exit 0 =='
HOME_D="${SANDBOX}/home-d"
mkdir -p "${HOME_D}" || exit 1
out="$(HOME="${HOME_D}" PATH="${WITH_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && ! printf '%s\n' "${out}" | grep -Fq '未偵測到 node'; then
  ok '有 node 時 install.sh exit 0 且不印無 node 警告'
else
  bad "有 node 時 install.sh 異常（exit=${rc}）"; echo "${out}"
fi

suggested_d="$(printf '%s\n' "${out}" | extract_suggested_json)"
if [ -n "${suggested_d}" ] && printf '%s' "${suggested_d}" | python3 -c '
import json, sys
data = json.load(sys.stdin)
cmds = [h["command"] for groups in data["hooks"].values() for g in groups for h in g["hooks"]]
assert any("destructive-check.js" in c for c in cmds), cmds
assert any("check-unicode-safety.js" in c for c in cmds), cmds
'; then
  ok '有 node 時建議 JSON 包含 destructive-check.js 與 check-unicode-safety.js'
else
  bad '有 node 時建議 JSON 缺少 .js hook'; echo "${suggested_d}"
fi

printf '%s\n' "${suggested_d}" > "${HOME_D}/.claude/settings.json"
out="$(HOME="${HOME_D}" PATH="${WITH_NODE_PATH}" bash "${FIXTURE}/scripts/verify-environment.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && printf '%s\n' "${out}" | grep -Fq 'ok: PreToolUse[Bash] → destructive-check.js' \
   && printf '%s\n' "${out}" | grep -Fq 'ok: PostToolUse[Write] → check-unicode-safety.js'; then
  ok '有 node 合併建議 JSON 後 verify-environment.sh exit 0'
else
  bad "有 node 驗證未通過（exit=${rc}）"; echo "${out}"
fi

echo '== (e) 第三方工具未安裝 skip；已安裝但 SHA 不符仍 exit 1 =='
printf 'tampered content\n' > "${HOME_C}/.claude/usage-statusline.py"
out="$(HOME="${HOME_C}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/scripts/verify-environment.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 1 ] && printf '%s\n' "${out}" | grep -Fq 'drift: usage-statusline SHA-256 與釘版不符'; then
  ok '第三方工具已安裝但 SHA 不符時回報 drift 並 exit 1'
else
  bad "第三方工具漂移未觸發失敗（exit=${rc}）"; echo "${out}"
fi
rm -f "${HOME_C}/.claude/usage-statusline.py"

echo '== (f) rtk 未安裝且 settings.json 含 rtk hook 時維持 warn =='
HOME="${HOME_C}" python3 -c '
import json
from pathlib import Path
p = Path.home() / ".claude" / "settings.json"
d = json.loads(p.read_text(encoding="utf-8"))
d["hooks"].setdefault("PreToolUse", []).append({"matcher": "Bash", "hooks": [{"type": "command", "command": "rtk hook claude"}]})
p.write_text(json.dumps(d, ensure_ascii=False, indent=2), encoding="utf-8")
'
out="$(HOME="${HOME_C}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/scripts/verify-environment.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && printf '%s\n' "${out}" | grep -Fq 'warn: rtk 未安裝'; then
  ok 'rtk 未安裝但 settings.json 含 rtk hook 時印出 warn'
else
  bad "rtk warn 行為不符（exit=${rc}）"; echo "${out}"
fi

echo '== (g) context-monitor.sh 70% 訊息不含 /session-handoff =='
CM_HOME="${SANDBOX}/cm-home"
mkdir -p "${CM_HOME}/.claude/state" || exit 1
printf '22500000\n' > "${CM_HOME}/.claude/state/context-usage-t071.txt"
out="$(printf '%s' '{"tool_name":"Bash","tool_input":{"command":"ls"},"session_id":"t071","tool_response":"hello"}' | HOME="${CM_HOME}" bash "${FIXTURE}/hooks/context-monitor.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 2 ] \
   && ! printf '%s\n' "${out}" | grep -Eq '(^|[[:space:]])/session-handoff([[:space:]]|$)' \
   && printf '%s\n' "${out}" | grep -Fq '直接寫入 plans/session-handoff-*.md 交接檔'; then
  ok 'context-monitor 70% 攔截訊息改為直接寫入交接檔、無 /session-handoff'
else
  bad "context-monitor 70% 訊息不符（exit=${rc}）"; echo "${out}"
fi

echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
