#!/usr/bin/env bash
# T-046 行為測試：pre-push 稽核紀錄
#
# 測什麼：
#   1. 正常推送：推送成功，push-audit.log 新增 1 筆，含 local sha、remote ref、時間、remote、pwd、env
#   2. log 檔不可寫入（chmod 000）：推送仍然成功，hook exit 0
#   3. 從 worktree 推送：寫入 common dir 的同一份 log
#   4. 紀錄內容不含指令列參數（args），且 ps 僅要求 ppid=,comm=
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="${REPO_ROOT}/scripts/hooks/pre-push"

# ponytail: native: 顯式帶入 TMPDIR 範本並正規化實體路徑，相容 macOS /tmp -> /private/tmp | upgrade if: 改用共用沙盒工具
if [ -n "${TMPDIR:-}" ]; then
  TMP="$(mktemp -d "${TMPDIR%/}/pre-push-audit.XXXXXX")" || exit 1
else
  TMP="$(mktemp -d)" || exit 1
fi
cleanup() {
  chmod -R u+rwX "${TMP}" 2>/dev/null || true
  rm -rf -- "${TMP}"
}
trap cleanup EXIT
TMP="$(cd "${TMP}" && pwd -P)"

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME='T-046 test' GIT_AUTHOR_EMAIL='test@example.com'
export GIT_COMMITTER_NAME='T-046 test' GIT_COMMITTER_EMAIL='test@example.com'

pass=0
fail=0
ok()  { echo "  ✅ $1"; pass=$((pass+1)); }
bad() { echo "  ❌ $1"; fail=$((fail+1)); }

REMOTE="${TMP}/remote.git"
WORK="${TMP}/work"
LOG="${WORK}/.git/push-audit.log"

git init --bare -q "${REMOTE}" || exit 1
git init -q "${WORK}" || exit 1
git -C "${WORK}" checkout -q -b main || exit 1
git -C "${WORK}" remote add origin "${REMOTE}" || exit 1
ln -sfn "${HOOK}" "${WORK}/.git/hooks/pre-push" || exit 1

echo "== 案例 1：正常推送 =="
printf 'hello 1\n' > "${WORK}/a.txt"
git -C "${WORK}" add a.txt || exit 1
git -C "${WORK}" commit -qm 'test: initial commit' || exit 1
sha1="$(git -C "${WORK}" rev-parse HEAD)"

out="$(env -u CODEX_SANDBOX -u CLAUDECODE HC_TERMINAL_ID='t046-term' git -C "${WORK}" push -q origin main 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ]; then
  ok "正常推送成功（exit 0）"
else
  bad "正常推送失敗（exit=${rc}）：${out}"
fi

if [ -f "${LOG}" ]; then
  count="$(grep -c '^=== ' "${LOG}" || true)"
  if [ "${count}" -eq 1 ]; then
    ok "push-audit.log 新增 1 筆紀錄"
  else
    bad "push-audit.log 筆數預期 1，實際 ${count}"
  fi
else
  bad "push-audit.log 未建立"
fi

if [ -f "${LOG}" ] \
   && grep -qF "${sha1}" "${LOG}" \
   && grep -qF "refs/heads/main" "${LOG}" \
   && grep -qE '^=== [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} [+-][0-9]{4} ===$' "${LOG}" \
   && grep -qF "remote: origin ${REMOTE}" "${LOG}" \
   && grep -qF "pwd: ${WORK}" "${LOG}" \
   && grep -qF "HC_TERMINAL_ID=t046-term" "${LOG}" \
   && grep -qF "CODEX_SANDBOX=-" "${LOG}"; then
  ok "紀錄內容含時間、local sha、remote ref、remote、pwd 與環境變數"
else
  bad "紀錄內容缺少預期欄位"; [ -f "${LOG}" ] && cat "${LOG}"
fi

echo
echo "== 案例 2：log 檔不可寫入（chmod 000）=="
printf 'hello 2\n' >> "${WORK}/a.txt"
git -C "${WORK}" add a.txt || exit 1
git -C "${WORK}" commit -qm 'test: second commit' || exit 1
sha2="$(git -C "${WORK}" rev-parse HEAD)"

chmod 000 "${LOG}"
out="$(git -C "${WORK}" push -q origin main 2>&1)"; rc=$?
chmod 644 "${LOG}"

remote_sha="$(git -C "${REMOTE}" rev-parse refs/heads/main 2>/dev/null || true)"
if [ "${rc}" -eq 0 ] && [ "${remote_sha}" = "${sha2}" ]; then
  ok "log 檔 chmod 000 時推送仍成功（exit 0）且遠端已更新"
else
  bad "log 檔 chmod 000 時推送異常（exit=${rc}, remote=${remote_sha}）：${out}"
fi

count_after_ro="$(grep -c '^=== ' "${LOG}" || true)"
if [ "${count_after_ro}" -eq 1 ]; then
  ok "不可寫時靜默略過，不破壞既有 log"
else
  bad "不可寫時筆數預期維持 1，實際 ${count_after_ro}"
fi

echo
echo "== 案例 3：從 worktree 推送寫入 common dir 同一份 log =="
WT="${TMP}/wt-feature"
git -C "${WORK}" worktree add -q -b feature/wt-test "${WT}" || exit 1
printf 'wt change\n' > "${WT}/wt.txt"
git -C "${WT}" add wt.txt || exit 1
git -C "${WT}" commit -qm 'test: worktree commit' || exit 1
sha_wt="$(git -C "${WT}" rev-parse HEAD)"

out="$(git -C "${WT}" push -q origin feature/wt-test 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ]; then
  ok "worktree 推送成功（exit 0）"
else
  bad "worktree 推送失敗（exit=${rc}）：${out}"
fi

count_after_wt="$(grep -c '^=== ' "${LOG}" || true)"
if [ "${count_after_wt}" -eq 2 ] \
   && grep -qF "${sha_wt}" "${LOG}" \
   && grep -qF "refs/heads/feature/wt-test" "${LOG}" \
   && [ ! -e "${WORK}/.git/worktrees/wt-feature/push-audit.log" ]; then
  ok "worktree 推送寫入 common dir 的同一份 log（累計 2 筆）"
else
  bad "worktree 推送未寫入 common dir 的同一份 log（筆數=${count_after_wt}）"; cat "${LOG}"
fi

echo
echo "== 案例 4：紀錄內容不含指令列參數（args）=="
SECRET_ARG="T046_SECRET_TOKEN_DO_NOT_LOG"
printf 'hello 4\n' >> "${WORK}/a.txt"
git -C "${WORK}" add a.txt || exit 1
git -C "${WORK}" commit -qm 'test: fourth commit' || exit 1

# 透過帶敏感引數的父層 bash 觸發推送，驗證 log 不出現指令列參數。
out="$(/bin/bash -c 'git -C "$1" push -q origin main' _ "${WORK}" "--token=${SECRET_ARG}" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && ! grep -qF "${SECRET_ARG}" "${LOG}"; then
  ok "真實推送的 log 不含父程序指令列參數"
else
  bad "推送失敗或 log 洩漏指令列參數（exit=${rc}）：${out}"
fi

# 以 mock ps 驗證 hook 只查 ppid=,comm=（不查 args）且最多記錄 6 層程序鏈。
MOCK_BIN="${TMP}/mock-bin"
MOCK_PS_ARGS="${TMP}/mock-ps-args.log"
mkdir -p "${MOCK_BIN}"
cat > "${MOCK_BIN}/ps" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "${MOCK_PS_ARGS}"
pid=""
while [ "\$#" -gt 0 ]; do
  case "\$1" in
    -p) pid="\$2"; shift 2 ;;
    *) shift ;;
  esac
done
case "\${pid}" in
  10) echo "   9 /usr/bin/git" ;;
  9)  echo "   8 /bin/bash" ;;
  8)  echo "   7 /bin/zsh" ;;
  7)  echo "   6 /usr/sbin/sshd" ;;
  6)  echo "   5 /sbin/init-parent" ;;
  5)  echo "   4 /sbin/level-6" ;;
  4)  echo "   1 /sbin/level-7-should-stop" ;;
  *)  echo "  10 /usr/bin/git" ;;
esac
EOF
chmod +x "${MOCK_BIN}/ps"

mock_out="$(cd "${WORK}" && PATH="${MOCK_BIN}:${PATH}" "${HOOK}" origin "${REMOTE}" <<< "refs/heads/main ${sha2} refs/heads/main ${sha1}" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && ! grep -qE 'args|command' "${MOCK_PS_ARGS}" \
   && grep -qF 'ppid=,comm=' "${MOCK_PS_ARGS}"; then
  ok "hook 呼叫 ps 僅使用 ppid=,comm=，未查詢 args"
else
  bad "hook 呼叫 ps 參數不符預期（exit=${rc}）：${mock_out}"; cat "${MOCK_PS_ARGS}" 2>/dev/null || true
fi

if grep -qF '/usr/bin/git' "${LOG}" && ! grep -qF 'level-7-should-stop' "${LOG}"; then
  ok "程序鏈最多記錄 6 層且僅含 pid 與 comm"
else
  bad "程序鏈層數或格式不符預期"; tail -n 10 "${LOG}"
fi

echo
echo "== 案例 5：remote URL 帳密遮罩與 scp 形式保留 =="
URL_TOKEN="T046_URL_TOKEN_SECRET"
url_out="$(cd "${WORK}" && "${HOOK}" origin "https://alice:${URL_TOKEN}@example.com/org/repo.git" <<< "refs/heads/main ${sha2} refs/heads/main ${sha1}" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && ! grep -qF "${URL_TOKEN}" "${LOG}" \
   && grep -qF "remote: origin https://***@example.com/org/repo.git" "${LOG}"; then
  ok "含 user:token 的 remote URL 已遮罩為 *** 且不洩漏 token"
else
  bad "含 user:token 的 remote URL 未正確遮罩（exit=${rc}）：${url_out}"; tail -n 10 "${LOG}"
fi

scp_out="$(cd "${WORK}" && "${HOOK}" origin "git@github.com:owner/repo.git" <<< "refs/heads/main ${sha2} refs/heads/main ${sha1}" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && grep -qF "remote: origin git@github.com:owner/repo.git" "${LOG}"; then
  ok "scp 形式 remote URL（git@github.com:owner/repo.git）原樣保留"
else
  bad "scp 形式 remote URL 未原樣保留（exit=${rc}）：${scp_out}"; tail -n 10 "${LOG}"
fi

DIRECT_USER="T046_DIRECT_USER"
DIRECT_TOKEN="T046_DIRECT_URL_TOKEN_999"
printf 'hello direct url\n' >> "${WORK}/a.txt"
git -C "${WORK}" add a.txt || exit 1
git -C "${WORK}" commit -qm 'test: direct url push' || exit 1
direct_out="$(git -C "${WORK}" push -q "file://${DIRECT_USER}:${DIRECT_TOKEN}@${REMOTE}" HEAD:refs/heads/direct-url 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] \
   && ! grep -qF "${DIRECT_TOKEN}" "${LOG}" \
   && ! grep -qF "${DIRECT_USER}" "${LOG}" \
   && grep -qF "remote: file://***@${REMOTE} file://***@${REMOTE}" "${LOG}"; then
  ok "直接對含 user:token 的 URL 真實推送時，\$1 與 \$2 皆已遮罩且整份 log 不含 token"
else
  bad "直接對含 user:token 的 URL 真實推送時遮罩異常（exit=${rc}）：${direct_out}"; tail -n 10 "${LOG}"
fi

echo
echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
