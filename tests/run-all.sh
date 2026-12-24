#!/usr/bin/env bash
# T-029：唯一全測入口，repo 模式只寫入自建的隔離 HOME／clone。
set -uo pipefail
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODE=repo
STRICT=0
usage() {
  echo "用法：bash tests/run-all.sh [--mode repo|live] [--strict] [--help]"
  echo 'repo：隔離 HOME 與 clone；live：額外驗證本機部署（會寫入本機 hook 日誌）。'
  echo '--strict：缺少環境前置條件或受 sandbox 限制略過的套件一律視為失敗。'
}
while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode)
      [ "$#" -ge 2 ] || { usage >&2; exit 2; }
      MODE="$2"; shift 2 ;;
    --strict) STRICT=1; shift ;;
    --help) usage; exit 0 ;;
    *) echo "未知參數：$1" >&2; usage >&2; exit 2 ;;
  esac
done
case "${MODE}" in repo|live) ;; *) usage >&2; exit 2 ;; esac
cd "${REPO_ROOT}" || exit 1
PYTHON_BIN=''
if [ -x "${REPO_ROOT}/.venv/bin/python" ]; then
  PYTHON_BIN="${REPO_ROOT}/.venv/bin/python"
else
  git_common_dir="$(git -C "${REPO_ROOT}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  if [ -n "${git_common_dir}" ]; then
    main_worktree_root="$(dirname "${git_common_dir}")"
    if [ -x "${main_worktree_root}/.venv/bin/python" ]; then
      PYTHON_BIN="${main_worktree_root}/.venv/bin/python"
    fi
  fi
fi
VENV_SKIP_REASON='缺少專案 .venv：請在 repo 根目錄執行 uv sync --locked'
ORIGINAL_HOME="${HOME}"
# ponytail: native: 顯式帶入 TMPDIR 範本避免 macOS mktemp -d 忽略 TMPDIR | upgrade if: 改用統一沙盒工具函式
if [ -n "${TMPDIR:-}" ]; then
  SANDBOX="$(mktemp -d "${TMPDIR%/}/run-all.XXXXXX")" || exit 1
else
  SANDBOX="$(mktemp -d)" || exit 1
fi
# ponytail: native: mktemp 與 trap 管理整批測試生命週期 | upgrade if: 需保留失敗 fixture 供互動除錯
trap 'rm -rf -- "${SANDBOX}"' EXIT
SANDBOX="$(cd "${SANDBOX}" && pwd -P)"
REPO_ROOT_REAL="$(cd "${REPO_ROOT}" && pwd -P)"
SANDBOX_IN_REPO=0
case "${SANDBOX}" in
  "${REPO_ROOT_REAL}/"*|"${REPO_ROOT}/"*) SANDBOX_IN_REPO=1 ;;
esac
# RUN_ALL_SIMULATE_NO_BIND=1：測試用環境變數，強制將「無法 bind 127.0.0.1」視為成立。
CAN_BIND_LOCALHOST=1
if [ "${RUN_ALL_SIMULATE_NO_BIND:-0}" = 1 ]; then
  CAN_BIND_LOCALHOST=0
elif ! python3 -I -B -c "import socket; s = socket.socket(socket.AF_INET, socket.SOCK_STREAM); s.bind(('127.0.0.1', 0)); s.close()" >/dev/null 2>&1; then
  CAN_BIND_LOCALHOST=0
fi
TMP_HOME="${SANDBOX}/home"
mkdir -p "${TMP_HOME}/.claude/scripts" "${SANDBOX}/tmp" || exit 1
# wrapper 與 paths.sh 仍使用 HOME 下的依賴，副本一律來自本次 repo 原始碼。
cp -R "${REPO_ROOT}/hooks/." "${TMP_HOME}/.claude/scripts/" || exit 1
passed=0
failed=0
skipped=0
run_suite() {
  local name="$1" rc
  shift
  echo; echo "== 套件：${name} =="
  "$@"; rc=$?
  if [ "${rc}" -eq 0 ]; then
    passed=$((passed+1)); echo "[PASS] ${name}"
  else
    failed=$((failed+1)); echo "[FAIL] ${name}（exit=${rc}）"
  fi
}
skip_suite() {
  local name="$1" reason="$2"
  if [ "${STRICT}" -eq 1 ]; then
    failed=$((failed+1)); echo "[FAIL] ${name}：${reason}（--strict）"
  else
    skipped=$((skipped+1)); echo "[SKIP] ${name}：${reason}"
  fi
}
run_venv_suite() {
  local name="$1"
  shift
  if [ -z "${PYTHON_BIN}" ]; then
    skip_suite "${name}" "${VENV_SKIP_REASON}"
  else
    run_suite "${name}" repo_env "${PYTHON_BIN}" -B "$@"
  fi
}
repo_env() (
  export HOME="${TMP_HOME}" TMPDIR="${SANDBOX}/tmp"
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  export GIT_AUTHOR_NAME='T-029 fixture' GIT_AUTHOR_EMAIL='fixture@example.com'
  export GIT_COMMITTER_NAME="${GIT_AUTHOR_NAME}" GIT_COMMITTER_EMAIL="${GIT_AUTHOR_EMAIL}"
  export PYTHONDONTWRITEBYTECODE=1
  "$@"
)
post_merge_suite() (
  export HOME="${SANDBOX}/post-merge-home"
  local clone="${SANDBOX}/clone"
  mkdir -p "${HOME}/.codex" || exit 1
  git clone -q "${REPO_ROOT}" "${clone}" || exit 1
  # 未追蹤副本承接工作樹中的本輪修正，不更動 clone 的 tracked 狀態。
  cp "${REPO_ROOT}/tests/post-merge-drift-check-test.sh" "${clone}/tests/t029-isolated-post-merge.sh" || exit 1
  bash "${clone}/bootstrap/install.sh" || exit 1
  git -C "${HOME}/.claude/skills" init -q || exit 1
  printf '# Legacy fixture\n' > "${HOME}/.claude/skills/REFERENCE.md"
  git -C "${HOME}/.claude/skills" add REFERENCE.md || exit 1
  git -C "${HOME}/.claude/skills" commit -qm 'test: legacy fixture' || exit 1
  AI_DEV_WORKFLOW_ISOLATED_CLONE=1 bash "${clone}/tests/t029-isolated-post-merge.sh"
)
run_suite hook-behavior repo_env env HOOKS_DIR="${REPO_ROOT}/hooks" bash tests/hook-behavior-probe.sh
run_suite supply-chain repo_env bash tests/supply-chain-scan-test.sh "${REPO_ROOT}/hooks/scan-supply-chain-iocs.js"
run_suite git-clean-guard repo_env bash tests/git-clean-guard-test.sh --repo-only
run_suite herdr-deploy repo_env bash tests/herdr-deploy-test.sh
run_suite agy-helper repo_env python3 -B -m unittest tests/agy-helper-test.py
run_suite agents-dir-tracking repo_env bash tests/agents-dir-tracking-test.sh
# ponytail: native: 透過 PATH 前置讓未改動的 frontmatter-validator-test.sh 在 worktree 沿用主 repo .venv | upgrade if: 該腳本支援 PYTHON_BIN 環境變數覆寫
if [ -z "${PYTHON_BIN}" ]; then
  skip_suite frontmatter-validator "${VENV_SKIP_REASON}"
else
  run_suite frontmatter-validator repo_env env PATH="$(dirname "${PYTHON_BIN}"):${PATH}" bash tests/frontmatter-validator-test.sh
fi
run_suite hook-registration repo_env bash tests/hook-registration-test.sh
run_suite install-minimal-env repo_env bash tests/install-minimal-env-test.sh
run_suite rule-modules repo_env bash tests/rule-modules-test.sh
if [ "${SANDBOX_IN_REPO}" -eq 1 ]; then
  skip_suite workflow-mirror "暫存目錄在 repo 內（${SANDBOX}）"
else
  run_suite workflow-mirror repo_env python3 -B -I -S tests/workflow-mirror-test.py
fi
run_suite ssd-offline-resilience repo_env python3 -B tests/ssd-offline-resilience-test.py
run_venv_suite report-tools tests/report-tools-test.py
if [ -z "${PYTHON_BIN}" ]; then
  skip_suite dispatch-tools "${VENV_SKIP_REASON}"
elif [ "${SANDBOX_IN_REPO}" -eq 1 ]; then
  skip_suite dispatch-tools "暫存目錄在 repo 內（${SANDBOX}）"
elif [ "${CAN_BIND_LOCALHOST}" -eq 0 ]; then
  skip_suite dispatch-tools 'sandbox 無法 bind 127.0.0.1'
else
  run_suite dispatch-tools repo_env "${PYTHON_BIN}" -B skills/dispatch-task-execution/scripts/dispatch-tools.py test
fi
run_venv_suite fragile-links skills/dispatch-task-execution/scripts/check-fragile-links.py self-test
run_venv_suite grilling skills/grilling/scripts/tests.py
for directory in skills report openspec; do
  if [ "${directory}" = report ]; then
    if [ ! -d "${REPO_ROOT}/report" ]; then
      skipped=$((skipped+1)); echo "[SKIP] frontmatter-report：report/ 目錄不存在"
      continue
    elif [ -z "$(find "${REPO_ROOT}/report" -type f -name '*.md' -print -quit 2>/dev/null)" ]; then
      skipped=$((skipped+1)); echo "[SKIP] frontmatter-report：report/ 無任何報告檔（*.md）"
      continue
    fi
  fi
  run_venv_suite "frontmatter-${directory}" skills/scripts/validate-frontmatter.py --quiet --dir "${directory}"
done

# 先盤點前置條件，不把缺少真實非 3.11 Python 的負向測試算成通過。
python_reason=''
[ -x "${REPO_ROOT}/.venv/bin/python" ] || python_reason='缺少專案 .venv'
command -v uv >/dev/null 2>&1 || python_reason="${python_reason:+${python_reason}；}缺少 uv"
wrong_python=0
for candidate in /usr/bin/python3 "$(command -v python3)"; do
  if [ -x "${candidate}" ] && "${candidate}" -I -B -c 'import sys; sys.exit(0 if sys.version_info[:2] != (3,11) else 1)' 2>/dev/null; then
    wrong_python=1; break
  fi
done
[ "${wrong_python}" -eq 1 ] || python_reason="${python_reason:+${python_reason}；}缺少非 3.11 系統 Python"
if [ -n "${python_reason}" ]; then
  if [ "${STRICT}" -eq 1 ]; then
    failed=$((failed+1)); echo "[FAIL] python-environment：${python_reason}（--strict）"
  else
    skipped=$((skipped+1)); echo "[SKIP] python-environment：${python_reason}"
  fi
else
  # uv 契約測試使用既有離線快取，但 fixture 與 HOME 仍在沙盒。
  uv_cache="$(uv cache dir)"
  if [ "$?" -eq 0 ]; then
    run_suite python-environment repo_env env UV_CACHE_DIR="${uv_cache}" bash tests/python-environment-test.sh
  else
    failed=$((failed+1)); echo '[FAIL] python-environment：無法取得 uv 離線快取目錄'
  fi
fi
run_suite post-merge-drift repo_env post_merge_suite
run_suite pre-push-audit repo_env bash tests/pre-push-audit-test.sh
run_suite closure-hygiene repo_env bash tests/closure-hygiene-test.sh
if [ "${ALLOW_THIRD_PARTY_EXEC:-0}" = 1 ]; then
  run_suite statusline bash tests/statusline-test.sh
else
  bash tests/statusline-test.sh
  rc=$?
  if [ "${rc}" -eq 0 ]; then
    skipped=$((skipped+1))
  else
    failed=$((failed+1)); echo "[FAIL] statusline 授權閘門（exit=${rc}）"
  fi
fi
if [ "${MODE}" = live ]; then
  run_suite live-hook-behavior env -u HOOKS_DIR HOME="${ORIGINAL_HOME}" bash tests/hook-behavior-probe.sh
  run_suite live-supply-chain bash tests/supply-chain-scan-test.sh
  run_suite live-git-clean-guard bash tests/git-clean-guard-test.sh
  run_suite live-environment bash scripts/verify-environment.sh --strict-python
fi
echo; echo "通過套件: ${passed} / 失敗套件: ${failed} / 略過套件: ${skipped}"
if [ "${skipped}" -gt 0 ]; then
  echo "有 ${skipped} 個套件因環境限制略過，結果不等於全綠"
fi
[ "${failed}" -eq 0 ]
