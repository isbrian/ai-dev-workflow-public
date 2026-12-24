#!/usr/bin/env bash
# T-072：全域規則拆分（核心＋選用模組）行為測試。
# 所有安裝與驗證皆在 mktemp 建立的隔離 HOME／fixture 執行，絕不碰真實 HOME。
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

NO_NODE_PATH="/usr/bin:/bin"
pass=0
fail=0
ok() { echo "  PASS: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }

count_module_lines() {
  local file="$1"
  grep -Fc '<!-- managed by ai-dev-workflow bootstrap: module=' "${file}" 2>/dev/null || true
}

count_core_lines() {
  local file="$1"
  grep -Fc '<!-- managed by ai-dev-workflow bootstrap -->' "${file}" 2>/dev/null || true
}

extract_suggested_json() {
  python3 -c '
import json, sys
text = sys.stdin.read()
start_marker = "請取得使用者授權後，將下列 JSON 的缺漏項合併至既有 hooks（保留其他設定）：\n"
end_marker = "\n補齊後執行 ./scripts/verify-environment.sh"
if start_marker not in text or end_marker not in text:
    sys.exit(1)
raw = text.split(start_marker, 1)[1].split(end_marker, 1)[0]
print(json.dumps(json.loads(raw), ensure_ascii=False))
'
}

echo '== 1. 核心 rules/CLAUDE.md 不含已拆出的個人化條款字樣 =='
core_clean=1
for forbidden in '繁體中文' 'REQUIRED SKILL' '觸 D' 'Ponytail'; do
  if grep -Fq "${forbidden}" "${REPO_ROOT}/rules/CLAUDE.md"; then
    bad "核心 rules/CLAUDE.md 仍包含禁止字樣：${forbidden}"
    core_clean=0
  fi
done
if [ "${core_clean}" -eq 1 ]; then
  ok '核心 rules/CLAUDE.md 不含繁體中文、REQUIRED SKILL、觸 D、Ponytail'
fi

for mod in zh-tw dispatch-default rule-enforcement ponytail; do
  if [ -f "${REPO_ROOT}/rules/modules/${mod}.md" ] \
     && grep -Fq "選用模組：" "${REPO_ROOT}/rules/modules/${mod}.md" \
     && grep -Fq "./bootstrap/install.sh --rule-modules=${mod}" "${REPO_ROOT}/rules/modules/${mod}.md"; then
    ok "模組檔 rules/modules/${mod}.md 存在且含開頭說明與啟用方式"
  else
    bad "模組檔 rules/modules/${mod}.md 缺少檔案或開頭說明"
  fi
done

if grep -Fq '在獨立的 ponytail 專案' "${REPO_ROOT}/rules/modules/ponytail.md"; then
  bad 'ponytail.md 仍殘留「獨立的 ponytail 專案」無連結敘述'
else
  ok 'ponytail.md 已移除無連結的獨立專案敘述'
fi

echo '== 2. 預設安裝只有核心行，保留使用者自訂內容 =='
HOME_MAIN="${SANDBOX}/home-main"
mkdir -p "${HOME_MAIN}/.claude" || exit 1
cat > "${HOME_MAIN}/.claude/CLAUDE.md" <<'EOF'
# 使用者自訂開頭
@RTK.md
EOF

out="$(HOME="${HOME_MAIN}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
CLAUDE_MD="${HOME_MAIN}/.claude/CLAUDE.md"
if [ "${rc}" -eq 0 ] \
   && [ "$(count_core_lines "${CLAUDE_MD}")" -eq 1 ] \
   && [ "$(count_module_lines "${CLAUDE_MD}")" -eq 0 ] \
   && grep -Fq '# 使用者自訂開頭' "${CLAUDE_MD}" \
   && grep -Fq '@RTK.md' "${CLAUDE_MD}"; then
  ok '不帶參數安裝：1 行核心、0 行模組、保留使用者自訂內容'
else
  bad "不帶參數安裝結果不符（exit=${rc}）"; cat "${CLAUDE_MD}"
fi

# 補上使用者檔尾自訂內容，測試後續操作是否全程保留
printf '\n# 使用者自訂結尾\n' >> "${CLAUDE_MD}"

echo '== 3. --rule-modules=all → 4 行；不帶參數重跑保留 =='
out="$(HOME="${HOME_MAIN}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" --rule-modules=all 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && [ "$(count_core_lines "${CLAUDE_MD}")" -eq 1 ] \
   && [ "$(count_module_lines "${CLAUDE_MD}")" -eq 4 ] \
   && grep -Fq '@RTK.md' "${CLAUDE_MD}" \
   && grep -Fq '# 使用者自訂結尾' "${CLAUDE_MD}"; then
  ok '--rule-modules=all 新增 4 行模組且保留核心與使用者自訂內容'
else
  bad "--rule-modules=all 結果不符（exit=${rc}）"; cat "${CLAUDE_MD}"
fi

before_rerun="$(cat "${CLAUDE_MD}")"
out="$(HOME="${HOME_MAIN}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
after_rerun="$(cat "${CLAUDE_MD}")"
if [ "${rc}" -eq 0 ] && [ "${before_rerun}" = "${after_rerun}" ] && [ "$(count_module_lines "${CLAUDE_MD}")" -eq 4 ]; then
  ok '不帶參數重跑保留現有 4 個模組（冪等）'
else
  bad "不帶參數重跑未保留現有模組（exit=${rc}）"; cat "${CLAUDE_MD}"
fi

echo '== 4. --rule-modules=zh-tw → 只剩 1 行；--rule-modules=none → 0 行 =='
out="$(HOME="${HOME_MAIN}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" --rule-modules=zh-tw 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && [ "$(count_core_lines "${CLAUDE_MD}")" -eq 1 ] \
   && [ "$(count_module_lines "${CLAUDE_MD}")" -eq 1 ] \
   && grep -Fq 'module=zh-tw -->' "${CLAUDE_MD}" \
   && grep -Fq '# 使用者自訂開頭' "${CLAUDE_MD}" \
   && grep -Fq '# 使用者自訂結尾' "${CLAUDE_MD}"; then
  ok '--rule-modules=zh-tw 精確只剩 1 行（zh-tw）且保留使用者內容'
else
  bad "--rule-modules=zh-tw 結果不符（exit=${rc}）"; cat "${CLAUDE_MD}"
fi

out="$(HOME="${HOME_MAIN}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" --rule-modules=none 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && [ "$(count_core_lines "${CLAUDE_MD}")" -eq 1 ] \
   && [ "$(count_module_lines "${CLAUDE_MD}")" -eq 0 ] \
   && grep -Fq '# 使用者自訂開頭' "${CLAUDE_MD}" \
   && grep -Fq '# 使用者自訂結尾' "${CLAUDE_MD}"; then
  ok '--rule-modules=none 移除全部模組行且保留核心與使用者內容'
else
  bad "--rule-modules=none 結果不符（exit=${rc}）"; cat "${CLAUDE_MD}"
fi

echo '== 5. 空白／重複去重與參數順序相容 =='
out="$(HOME="${HOME_MAIN}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" --rule-modules=' ponytail , zh-tw , ponytail ' --with-vendors 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && [ "$(count_module_lines "${CLAUDE_MD}")" -eq 2 ] \
   && grep -Fq 'module=zh-tw -->' "${CLAUDE_MD}" \
   && grep -Fq 'module=ponytail -->' "${CLAUDE_MD}"; then
  ok '空白、重複項目去重並與 --with-vendors 任意順序併用成功'
else
  bad "空白／重複／併用參數失敗（exit=${rc}）"; echo "${out}"; cat "${CLAUDE_MD}"
fi

echo '== 6. 非法模組名稱與路徑穿越 → exit 2 且不改檔 =='
snapshot="$(cat "${CLAUDE_MD}")"
for bad_arg in '--rule-modules=unknown-mod' '--rule-modules=../zh-tw' '--rule-modules=zh-tw,' '--rule-modules=' '--rule-modules=zh-tw,,ponytail'; do
  out="$(HOME="${HOME_MAIN}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" "${bad_arg}" 2>&1)"; rc=$?
  if [ "${rc}" -eq 2 ] \
     && printf '%s\n' "${out}" | grep -Fq 'zh-tw' \
     && [ "$(cat "${CLAUDE_MD}")" = "${snapshot}" ]; then
    ok "非法參數 ${bad_arg} → exit 2、列出可用模組且 CLAUDE.md 未變"
  else
    bad "非法參數 ${bad_arg} 處理異常（exit=${rc}）"; echo "${out}"
  fi
done

echo '== 7. Codex AGENTS.md 與 Gemini GEMINI.md 受管區塊＝核心＋已啟用模組串接 =='
HOME_MULTI="${SANDBOX}/home-multi"
mkdir -p "${HOME_MULTI}/.codex" "${HOME_MULTI}/.gemini" || exit 1
out="$(HOME="${HOME_MULTI}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/bootstrap/install.sh" --rule-modules=zh-tw,ponytail 2>&1)"; rc=$?
if [ "${rc}" -ne 0 ]; then
  bad "多平台安裝失敗（exit=${rc}）"; echo "${out}"
fi

expected_bundle="${SANDBOX}/expected-bundle.md"
python3 -c '
import pathlib, sys
repo = pathlib.Path(sys.argv[1])
parts = [
    (repo / "rules/CLAUDE.md").read_text(encoding="utf-8"),
    (repo / "rules/modules/zh-tw.md").read_text(encoding="utf-8"),
    (repo / "rules/modules/ponytail.md").read_text(encoding="utf-8"),
]
out = parts[0]
for p in parts[1:]:
    out += ("\n" if out.endswith("\n") else "\n\n") + p
pathlib.Path(sys.argv[2]).write_text(out, encoding="utf-8")
' "${FIXTURE}" "${expected_bundle}"

expected_sha="$(shasum -a 256 "${expected_bundle}" | cut -d' ' -f1)"
for target_md in "${HOME_MULTI}/.codex/AGENTS.md" "${HOME_MULTI}/.gemini/GEMINI.md"; do
  if grep -Fq "<!-- BEGIN ai-dev-workflow rules sha256=${expected_sha}" "${target_md}" \
     && python3 -c '
import pathlib, sys
expected = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
actual = pathlib.Path(sys.argv[2]).read_text(encoding="utf-8")
assert expected in actual, "bundle content not found"
' "${expected_bundle}" "${target_md}"; then
    ok "$(basename "${target_md}") 受管區塊 SHA-256 與內容等於核心＋zh-tw＋ponytail 串接"
  else
    bad "$(basename "${target_md}") 受管區塊內容或 SHA 不符"
  fi
done

echo '== 8. verify-environment.sh 一致時 ok、刪除模組檔時失敗 =='
suggested="$(printf '%s\n' "${out}" | extract_suggested_json)"
printf '%s\n' "${suggested}" > "${HOME_MULTI}/.claude/settings.json"
verify_out="$(HOME="${HOME_MULTI}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/scripts/verify-environment.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && printf '%s\n' "${verify_out}" | grep -Fq 'ok: 規則模組 zh-tw' \
   && printf '%s\n' "${verify_out}" | grep -Fq 'ok: 規則模組 ponytail' \
   && printf '%s\n' "${verify_out}" | grep -Fq 'ok: ~/.codex/AGENTS.md 的 rules/CLAUDE.md 區塊與來源一致' \
   && printf '%s\n' "${verify_out}" | grep -Fq 'ok: ~/.gemini/GEMINI.md 的 rules/CLAUDE.md 區塊與來源一致'; then
  ok 'verify-environment.sh 在一致狀態下 exit 0 並回報 ok'
else
  bad "verify-environment.sh 一致狀態驗證失敗（exit=${rc}）"; echo "${verify_out}"
fi

# 刪掉已啟用的模組檔 → verify 必須失敗並回報 missing
mv "${FIXTURE}/rules/modules/ponytail.md" "${SANDBOX}/ponytail.md.bak"
verify_out="$(HOME="${HOME_MULTI}" PATH="${NO_NODE_PATH}" bash "${FIXTURE}/scripts/verify-environment.sh" 2>&1)"; rc=$?
mv "${SANDBOX}/ponytail.md.bak" "${FIXTURE}/rules/modules/ponytail.md"
if [ "${rc}" -eq 1 ] && printf '%s\n' "${verify_out}" | grep -Fq 'missing: 規則模組檔案不存在'; then
  ok '刪除已啟用的模組檔時 verify-environment.sh 印出 missing 並 exit 1'
else
  bad "刪除模組檔時 verify-environment.sh 未失敗（exit=${rc}）"; echo "${verify_out}"
fi

echo '== 9. repo 搬移後不帶參數重跑 install.sh 更新核心與模組路徑 =='
MOVED_FIXTURE="${SANDBOX}/repo-moved"
cp -R "${FIXTURE}" "${MOVED_FIXTURE}" || exit 1
out="$(HOME="${HOME_MULTI}" PATH="${NO_NODE_PATH}" bash "${MOVED_FIXTURE}/bootstrap/install.sh" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && grep -Fq "@${MOVED_FIXTURE}/rules/CLAUDE.md  <!-- managed by ai-dev-workflow bootstrap -->" "${HOME_MULTI}/.claude/CLAUDE.md" \
   && grep -Fq "@${MOVED_FIXTURE}/rules/modules/zh-tw.md  <!-- managed by ai-dev-workflow bootstrap: module=zh-tw -->" "${HOME_MULTI}/.claude/CLAUDE.md" \
   && grep -Fq "@${MOVED_FIXTURE}/rules/modules/ponytail.md  <!-- managed by ai-dev-workflow bootstrap: module=ponytail -->" "${HOME_MULTI}/.claude/CLAUDE.md"; then
  ok 'repo 搬移後不帶參數重跑會同步更新核心與已啟用模組路徑'
else
  bad "repo 搬移後路徑未正確更新（exit=${rc}）"; cat "${HOME_MULTI}/.claude/CLAUDE.md"
fi

echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
