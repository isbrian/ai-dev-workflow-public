#!/usr/bin/env bash
# 唯讀環境檢查：symlink 有效性、@import 一致性、Codex 同步、git working tree 狀態、workflow 版本。
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLAUDE_DIR="${HOME}/.claude"
SKILLS_TARGET_DIR="${CLAUDE_DIR}/skills"
CLAUDE_MD="${CLAUDE_DIR}/CLAUDE.md"
IMPORT_MARKER="<!-- managed by ai-dev-workflow bootstrap -->"
IMPORT_LINE="@${REPO_ROOT}/rules/CLAUDE.md  ${IMPORT_MARKER}"
MODULE_MARKER_PREFIX="<!-- managed by ai-dev-workflow bootstrap: module="
ALL_RULE_MODULES=("zh-tw" "dispatch-default" "rule-enforcement" "ponytail")

is_valid_rule_module() {
  case "$1" in
    zh-tw|dispatch-default|rule-enforcement|ponytail) return 0 ;;
    *) return 1 ;;
  esac
}

# build_rules_bundle <輸出檔> <repo 根目錄> [模組名稱...]
# 依傳入順序（呼叫端固定為 zh-tw、dispatch-default、rule-enforcement、ponytail）串接核心與選用模組，
# 模組之間以一個空行分隔；未傳模組時輸出與 rules/CLAUDE.md 逐位元組相同。
build_rules_bundle() {
  local out_file="$1" repo_root="$2" mod mod_file
  shift 2
  cat "${repo_root}/rules/CLAUDE.md" > "${out_file}"
  for mod in "$@"; do
    mod_file="${repo_root}/rules/modules/${mod}.md"
    if [ -s "${out_file}" ] && [ -n "$(tail -c 1 "${out_file}")" ]; then
      printf '\n\n' >> "${out_file}"
    else
      printf '\n' >> "${out_file}"
    fi
    cat "${mod_file}" >> "${out_file}"
  done
}

# T-022：預設維持既有相容模式，只有明確指定才強制驗證開發環境。
strict_python=0
strict_python_bad=0
PROJECT_PYTHON="${REPO_ROOT}/.venv/bin/python"
case "$#" in
  0) ;;
  1)
    case "$1" in
      --strict-python) strict_python=1 ;;
      -h|--help) echo "用法：$0 [--strict-python]"; exit 0 ;;
      *) echo "錯誤：未知參數 $1" >&2; exit 2 ;;
    esac ;;
  *) echo "用法：$0 [--strict-python]" >&2; exit 2 ;;
esac

UV_MIN_VERSION="0.9.2"

# T-024：每個失敗分支各有專屬代碼（[E_*]），測試以代碼比對，避免寬鬆字串假通過。
check_project_python() {
  if [ -L "${REPO_ROOT}/.venv" ] || [ ! -x "${PROJECT_PYTHON}" ] || [ ! -f "${REPO_ROOT}/.venv/pyvenv.cfg" ]; then
    echo "  missing: [E_VENV_MISSING] 本專案 .venv 不存在、是 symlink，或缺 bin/python／pyvenv.cfg"
    return 1
  fi
  # 版本、是否為 venv、venv 是否就是本 repo 的 .venv 分開判斷，並印出實際值。
  local py_diag
  if ! py_diag="$("${PROJECT_PYTHON}" -I -B -c '
import sys
from pathlib import Path
v = "%d.%d" % sys.version_info[:2]
if v != "3.11":
    print("[E_PY_VERSION] 專案環境必須使用 Python 3.11，實際為 %s" % v); sys.exit(1)
if sys.prefix == sys.base_prefix:
    print("[E_NOT_VENV] .venv/bin/python 不是虛擬環境（sys.prefix == sys.base_prefix：%s）" % sys.prefix); sys.exit(1)
if Path(sys.prefix).resolve() != Path(sys.argv[1]).resolve():
    print("[E_VENV_PATH] 虛擬環境路徑不符：期望 %s，實際 %s" % (Path(sys.argv[1]).resolve(), Path(sys.prefix).resolve())); sys.exit(1)
' "${REPO_ROOT}/.venv" 2>&1)"; then
    echo "  error: ${py_diag:-[E_PY_VERSION] 無法執行專案 Python}"
    return 1
  fi
  # 以實際 sys.path 判斷是否繼承全域套件（pyvenv.cfg 重複 key 時以最後一列為準，grep 判斷不可靠）。
  if ! "${PROJECT_PYTHON}" -I -B -c '
import sys, sysconfig
base = {sysconfig.get_paths(vars={"base": sys.base_prefix, "platbase": sys.base_prefix})[k] for k in ("purelib", "platlib")}
sys.exit(1 if base & set(sys.path) else 0)
' 2>/dev/null; then
    echo "  error: [E_SITE_PACKAGES] 專案 .venv 不得繼承全域 site-packages（檢查 pyvenv.cfg 的 include-system-site-packages）"
    return 1
  fi
  if [ ! -f "${REPO_ROOT}/pyproject.toml" ] || [ ! -f "${REPO_ROOT}/uv.lock" ]; then
    echo "  missing: [E_LOCK_MISSING] pyproject.toml 或 uv.lock 不存在"
    return 1
  fi
  if ! command -v uv >/dev/null 2>&1; then
    echo "  missing: [E_UV_MISSING] uv（嚴格依賴驗證需要 uv ${UV_MIN_VERSION} 以上）"
    return 1
  fi
  # uv 太舊時 uv sync 也會失敗，先單獨檢查，避免被誤報成依賴漂移。
  local uv_version
  uv_version="$(uv --version 2>/dev/null | awk '{print $2}')"
  if ! "${PROJECT_PYTHON}" -I -B -c 'import sys; t=lambda s: tuple(int(x) for x in s.split(".")[:3]); sys.exit(0 if t(sys.argv[1]) >= t(sys.argv[2]) else 1)' "${uv_version}" "${UV_MIN_VERSION}" 2>/dev/null; then
    echo "  error: [E_UV_VERSION] uv 版本需 ${UV_MIN_VERSION} 以上，實際為 ${uv_version:-未知}"
    return 1
  fi
  # --check 不同步環境；--locked 拒絕重寫鎖版；離線且禁止下載 Python、建置套件。
  # 指定本 repo 的環境，避免呼叫端 cwd 或已啟用的其他 venv 影響檢查。
  if ! (cd "${REPO_ROOT}" && env -u VIRTUAL_ENV -u UV_PROJECT -u UV_WORKING_DIRECTORY -u UV_PYTHON -u UV_ACTIVE -u UV_FROZEN -u UV_INEXACT UV_PROJECT_ENVIRONMENT="${REPO_ROOT}/.venv" uv sync --project "${REPO_ROOT}" --python "${PROJECT_PYTHON}" --check --locked --offline --no-python-downloads --no-build); then
    echo "  error: [E_UV_CHECK] 已安裝套件或依賴宣告與 uv.lock 不一致（亦可能是離線快取不足；上方為 uv 原始訊息），請明確執行鎖版同步後重跑"
    return 1
  fi
  if ! "${PROJECT_PYTHON}" -I -B -c 'import yaml, jsonschema'; then
    echo "  error: [E_IMPORT] 專案依賴無法載入（PyYAML / jsonschema）"
    return 1
  fi
  echo "  ok: Python 3.11 與鎖定依賴一致"
}

if [ "${strict_python}" -eq 1 ]; then
  echo "== Python 專案環境（嚴格模式） =="
  check_project_python || strict_python_bad=1
fi

# 僅開發工具使用專案 Python；安全 hook 檢查仍沿用原有系統入口。
workspace_python() {
  if [ "${strict_python}" -eq 1 ]; then
    [ "${strict_python_bad}" -eq 0 ] || return 1
    # -I：不把呼叫端 cwd／腳本目錄放進 sys.path（dispatch-tools.py 會自行加入自身目錄）。
    "${PROJECT_PYTHON}" -I -B "$@"
  else
    python3 "$@"
  fi
}

# T-035：只檢查專案 Herdr 規約區塊，其他工具專屬內容不參與比對。
check_project_rules() {
  local rules_root="$1" claude_hash agents_hash
  if [ ! -f "${rules_root}/CLAUDE.md" ] || [ ! -f "${rules_root}/AGENTS.md" ]; then
    echo "  skip: 缺少專案 CLAUDE.md 或 AGENTS.md"
    return 0
  fi
  # ponytail: native: awk 擷取並驗證唯一成對標記、shasum 保留區塊空白差異 | upgrade if: 需要比對多種規約區塊
  extract_herdr_rules() {
    awk '
      $0 == "<!-- BEGIN HERDR-MULTI-AGENT-RULES -->" { begins++; if (active || ends) bad=1; active=1 }
      active { print }
      $0 == "<!-- END HERDR-MULTI-AGENT-RULES -->" { ends++; if (!active) bad=1; active=0 }
      END { if (bad || active || begins != 1 || ends != 1) exit 1 }
    ' "$1"
  }
  if ! claude_hash="$(extract_herdr_rules "${rules_root}/CLAUDE.md" | shasum -a 256)" \
    || ! agents_hash="$(extract_herdr_rules "${rules_root}/AGENTS.md" | shasum -a 256)"; then
    echo "  drift: [E_RULE_DRIFT] CLAUDE.md 或 AGENTS.md 的 Herdr 規約標記缺漏或未成對"
    return 1
  fi
  if [ "${claude_hash}" != "${agents_hash}" ]; then
    echo "  drift: [E_RULE_DRIFT] CLAUDE.md 與 AGENTS.md 的 Herdr 規約區塊不一致"
    return 1
  fi
  echo "  ok: CLAUDE.md 與 AGENTS.md 的 Herdr 規約區塊一致"
}

echo "== 專案內部雙生規則 =="
rule_bad=0
check_project_rules "${REPO_ROOT}" || rule_bad=1

echo "== Skill symlinks =="
# 聯集：repo 端目前有的 skill 目錄 + ~/.claude/skills 端「指向這個 repo」的 symlink。
# 只看 repo 端會漏掉「skill 已從 repo 移除，但本機 symlink 還在」的失效案例。
repo_names=""
if [ -d "${REPO_ROOT}/skills" ]; then
  for d in "${REPO_ROOT}/skills"/*/; do
    [ -d "${d}" ] || continue
    [ -f "${d}SKILL.md" ] || continue
    repo_names="${repo_names}$(basename "${d}")"$'\n'
  done
fi

linked_names=""
if [ -d "${SKILLS_TARGET_DIR}" ]; then
  for target in "${SKILLS_TARGET_DIR}"/*; do
    [ -L "${target}" ] || continue
    case "$(readlink "${target}")" in
      "${REPO_ROOT}/skills/"*) linked_names="${linked_names}$(basename "${target}")"$'\n' ;;
    esac
  done
fi

all_names="$(printf '%s%s' "${repo_names}" "${linked_names}" | sed '/^$/d' | sort -u)"

if [ -z "${all_names}" ]; then
  echo "  (no repo-managed skills)"
else
  while IFS= read -r name; do
    target="${SKILLS_TARGET_DIR}/${name}"
    if [ -L "${target}" ] && [ -e "${target}" ]; then
      echo "  ok: ${name}"
    elif [ -L "${target}" ]; then
      echo "  broken: ${name} -> $(readlink "${target}")（目標不存在：repo 搬家／外接硬碟未掛載，或 skill 已移除；不會自動刪除）"
    else
      echo "  missing: ${name}（尚未建立 symlink，執行 ./bootstrap/install.sh）"
    fi
  done <<< "${all_names}"
fi

echo "== Vendor skills =="
# 第三方 skill 的實體在 vendor/<name>/，上面那段只認 ${REPO_ROOT}/skills/ 開頭的
# symlink，掃不到這類，所以獨立檢查。upstream/ 不在版控內，換機器後需要 restore。
vendor_found=0
if [ -d "${REPO_ROOT}/vendor" ]; then
  for vendor_env in "${REPO_ROOT}/vendor"/*/vendor.env; do
    [ -f "${vendor_env}" ] || continue
    vendor_found=1
    vendor_dir="$(dirname "${vendor_env}")"

    VENDOR_SKILL_NAME=""
    VENDOR_SKILL_PATH=""
    VENDOR_RESTORE_SCRIPT=""
    VENDOR_PINNED_COMMIT=""
    VENDOR_BUNDLE_FILE=""
    VENDOR_BUNDLE_SHA256=""
    # shellcheck source=/dev/null
    . "${vendor_env}"
    [ -n "${VENDOR_SKILL_NAME}" ] || continue

    vsrc="${vendor_dir}/${VENDOR_SKILL_PATH}"
    vtarget="${SKILLS_TARGET_DIR}/${VENDOR_SKILL_NAME}"

    if [ ! -d "${vsrc}" ]; then
      echo "  not restored: ${VENDOR_SKILL_NAME}（執行 ./bootstrap/install.sh --with-vendors）"
      continue
    elif [ -L "${vtarget}" ] && [ "$(readlink "${vtarget}")" = "${vsrc}" ]; then
      echo "  ok: ${VENDOR_SKILL_NAME}"
    elif [ -L "${vtarget}" ]; then
      echo "  stale: ${VENDOR_SKILL_NAME} -> $(readlink "${vtarget}")（執行 ./bootstrap/install.sh 修復）"
    elif [ -e "${vtarget}" ]; then
      echo "  conflict: ${SKILLS_TARGET_DIR}/${VENDOR_SKILL_NAME} 是真實檔案／目錄"
    else
      echo "  missing: ${VENDOR_SKILL_NAME}（尚未建立 symlink，執行 ./bootstrap/install.sh）"
    fi

    # 別台機器更新了 vendor.env 的鎖定 commit，本機 upstream 卻還停在舊版
    if [ -n "${VENDOR_PINNED_COMMIT}" ] \
      && ! git -C "${vsrc}" merge-base --is-ancestor "${VENDOR_PINNED_COMMIT}" HEAD 2>/dev/null; then
      echo "  pin outdated: ${VENDOR_SKILL_NAME} 未包含鎖定 commit ${VENDOR_PINNED_COMMIT:0:8}（見該 vendor 的 PINNED_COMMIT.md）"
    fi
    # 實際被執行的預建檔被改過
    if [ -n "${VENDOR_BUNDLE_SHA256}" ] \
      && [ "$(shasum -a 256 "${vsrc}/${VENDOR_BUNDLE_FILE}" 2>/dev/null | awk '{print $1}')" != "${VENDOR_BUNDLE_SHA256}" ]; then
      echo "  bundle mismatch: ${VENDOR_SKILL_NAME} 的 ${VENDOR_BUNDLE_FILE} SHA-256 與 vendor.env 不符，停止使用並重新審核"
    fi
  done
fi
if [ "${vendor_found}" -eq 0 ]; then
  echo "  (no vendor skills)"
fi

echo "== @import consistency =="
if [ -f "${CLAUDE_MD}" ] && grep -qF "${IMPORT_LINE}" "${CLAUDE_MD}"; then
  echo "  ok: 路徑與目前 repo 位置一致"
elif [ -f "${CLAUDE_MD}" ] && grep -qF "${IMPORT_MARKER}" "${CLAUDE_MD}"; then
  echo "  stale: import 行存在但路徑不符，執行 ./bootstrap/install.sh 修復"
else
  echo "  missing: ${CLAUDE_MD} 內找不到 managed import 行"
fi

rule_modules_bad=0
enabled_rule_modules=()
if [ -f "${CLAUDE_MD}" ]; then
  mod_seen=""
  while IFS= read -r line || [ -n "${line}" ]; do
    case "${line}" in
      *"${MODULE_MARKER_PREFIX}"*)
        mod="${line#*"${MODULE_MARKER_PREFIX}"}"
        mod="${mod%% -->*}"
        if ! is_valid_rule_module "${mod}"; then
          echo "  missing: 未知或不合法的規則模組 ${mod}（可用模組：zh-tw, dispatch-default, rule-enforcement, ponytail）"
          rule_modules_bad=1
          continue
        fi
        mod_file="${REPO_ROOT}/rules/modules/${mod}.md"
        expected_mod_line="@${mod_file}  ${MODULE_MARKER_PREFIX}${mod} -->"
        if [ ! -f "${mod_file}" ]; then
          echo "  missing: 規則模組檔案不存在：${mod_file}"
          rule_modules_bad=1
        elif [ "${line}" != "${expected_mod_line}" ]; then
          echo "  stale: 規則模組 ${mod} 路徑不符，執行 ./bootstrap/install.sh 修復"
          case " ${mod_seen} " in
            *" ${mod} "*) ;;
            *) mod_seen="${mod_seen} ${mod}" ;;
          esac
        else
          echo "  ok: 規則模組 ${mod}"
          case " ${mod_seen} " in
            *" ${mod} "*) ;;
            *) mod_seen="${mod_seen} ${mod}" ;;
          esac
        fi
        ;;
    esac
  done < "${CLAUDE_MD}"
  for mod in "${ALL_RULE_MODULES[@]}"; do
    case " ${mod_seen} " in
      *" ${mod} "*) enabled_rule_modules+=("${mod}") ;;
    esac
  done
fi

RULES_BUNDLE_TMP=""
if [ -d "${HOME}/.codex" ] || [ -d "${HOME}/.gemini" ]; then
  RULES_BUNDLE_TMP="$(mktemp)"
  trap 'rm -f "${RULES_BUNDLE_TMP:-}"' EXIT
  build_rules_bundle "${RULES_BUNDLE_TMP}" "${REPO_ROOT}" ${enabled_rule_modules[@]+"${enabled_rule_modules[@]}"}
fi

# check_agents_skill_links：檢查 ~/.agents/skills 是否全部指向本 repo
check_agents_skill_links() {
  local bad=0 name target
  while IFS= read -r name; do
    [ -n "${name}" ] || continue
    target="${HOME}/.agents/skills/${name}"
    if [ "$(readlink "${target}" 2>/dev/null)" != "${REPO_ROOT}/skills/${name}" ]; then
      echo "  not-linked: ${name}（~/.agents/skills 不是指向本 repo 的 symlink，執行 ./bootstrap/install.sh）"
      bad=1
    fi
  done <<< "${repo_names}"
  [ "${bad}" -eq 0 ] && echo "  ok: ~/.agents/skills 全部指向本 repo"
  return 0
}

# check_managed_block <目標檔> <顯示路徑> <BEGIN 前綴> <來源檔> <名稱>：比對受管區塊標記內的 sha256 與來源檔
check_managed_block() {
  local target_md="$1" display_md="$2" prefix="$3" src="$4" label="$5" sha
  sha="$(shasum -a 256 "${src}" | cut -d' ' -f1)"
  if grep -qF "${prefix} sha256=${sha}" "${target_md}" 2>/dev/null; then
    echo "  ok: ${display_md} 的 ${label} 區塊與來源一致"
  elif grep -qF "${prefix}" "${target_md}" 2>/dev/null; then
    echo "  stale: ${display_md} 的 ${label} 區塊過期（來源已變更），執行 ./bootstrap/install.sh"
  else
    echo "  missing: ${display_md} 沒有 ${label} 區塊，執行 ./bootstrap/install.sh"
  fi
}

echo "== Codex =="
if [ ! -d "${HOME}/.codex" ]; then
  echo "  skip: 本機沒有 ~/.codex"
else
  check_agents_skill_links
  check_managed_block "${HOME}/.codex/AGENTS.md" "~/.codex/AGENTS.md" "<!-- BEGIN ai-dev-workflow rules" "${RULES_BUNDLE_TMP}" "rules/CLAUDE.md"
  if [ -f "${HOME}/.agents/AGENTS.md" ]; then
    check_managed_block "${HOME}/.codex/AGENTS.md" "~/.codex/AGENTS.md" "<!-- BEGIN ~/.agents/AGENTS.md" "${HOME}/.agents/AGENTS.md" "~/.agents/AGENTS.md"
  fi
fi

echo "== Antigravity =="
if [ ! -d "${HOME}/.gemini" ]; then
  echo "  skip: 本機沒有 ~/.gemini"
else
  check_agents_skill_links
  check_managed_block "${HOME}/.gemini/GEMINI.md" "~/.gemini/GEMINI.md" "<!-- BEGIN ai-dev-workflow rules" "${RULES_BUNDLE_TMP}" "rules/CLAUDE.md"
  if [ -f "${HOME}/.gemini/GEMINI.md" ]; then
    gemini_md_size="$(wc -c < "${HOME}/.gemini/GEMINI.md" | tr -d ' ')"
    if [ "${gemini_md_size}" -gt 24000 ]; then
      echo "  warn: ~/.gemini/GEMINI.md 大小為 ${gemini_md_size} bytes，超過 Antigravity 單檔規則上限 24000 bytes"
    fi
  fi
fi

echo "== 全區工單 workspace =="
WORKSPACE_FILE="${CLAUDE_DIR}/workspace.yaml"
if [ -f "${WORKSPACE_FILE}" ]; then
  echo "  ok: ${WORKSPACE_FILE}"
else
  echo "  missing: ${WORKSPACE_FILE}（執行 ./bootstrap/install.sh 建立）"
fi
# PyYAML 檢查不綁 workspace.yaml 是否存在：沒有 workspace 也可能先裝好依賴
workspace_yaml_ok=0
if workspace_python -c "import yaml" 2>/dev/null; then
  echo "  ok: PyYAML 已安裝（ui --workspace / services 需要）"
  workspace_yaml_ok=1
elif [ "${strict_python}" -eq 1 ]; then
  echo "  skip: 專案 Python 環境未通過嚴格驗證"
else
  echo "  missing: PyYAML（ui --workspace / services 需要；建議依 README 建立專案 Python 環境）"
fi
# 逐 repo 檢查路徑：workspace.yaml 每台主機各一份，從別台複製來的 path 在這台可能不存在，
# 而 services 對這種情況仍是 exit 0，不在這裡點名就只會看到「無派工單」
if [ -f "${WORKSPACE_FILE}" ] && [ "${workspace_yaml_ok}" -eq 1 ]; then
  DISPATCH_TOOLS="${REPO_ROOT}/skills/dispatch-task-execution/scripts/dispatch-tools.py"
  if ws_json="$(workspace_python "${DISPATCH_TOOLS}" services --workspace-file "${WORKSPACE_FILE}" --json 2>/dev/null)"; then
    printf '%s' "${ws_json}" | workspace_python -c '
import json, sys
for r in json.load(sys.stdin)["repos"]:
    if not r["path_exists"]:
        print("  missing: %s 的路徑不存在：%s（從別台主機複製來的 workspace.yaml 要改成本機路徑，或外接硬碟沒掛載）" % (r["name"], r["path"]))
    elif r.get("error"):
        print("  warn: %s：%s" % (r["name"], r["error"]))
    elif not r["exists"]:
        print("  warn: %s 沒有派工單：%s" % (r["name"], r["file"]))
    else:
        print("  ok: %s" % r["name"])
'
  else
    echo "  missing: dispatch-tools.py services 執行失敗（YAML 錯誤或某個 repo 權限不足；直接執行它看錯誤訊息）"
  fi
fi

echo "== 全域 hook 腳本 =="
# hooks/ 是全域 hook 腳本的版控來源，install.sh 會部署到 ~/.claude/scripts/。
# 存在性不足以證明有效（2026-10-25 有三個 hook 靜默失效），所以這裡逐檔比對
# 內容（cmp 逐位元組），並提示用行為測試驗證實際行為。
# SHA-256 只用於 third_party/ 釘版與 Codex 受管區塊，不用在這裡。
HOOKS_SRC_DIR="${REPO_ROOT}/hooks"
HOOKS_TARGET_DIR="${CLAUDE_DIR}/scripts"
if [ -d "${HOOKS_SRC_DIR}" ]; then
  hooks_bad=0
  while IFS= read -r src; do
    rel="${src#"${HOOKS_SRC_DIR}/"}"
    target="${HOOKS_TARGET_DIR}/${rel}"
    if [ ! -e "${target}" ]; then
      echo "  missing: ${rel}（執行 ./bootstrap/install.sh 部署）"
      hooks_bad=1
    elif cmp -s "${src}" "${target}"; then
      echo "  ok: ${rel}"
    else
      echo "  stale: ${rel} 與 repo 版本不一致（執行 ./bootstrap/install.sh 同步）"
      hooks_bad=1
    fi
  done < <(find "${HOOKS_SRC_DIR}" -type f ! -name '*.md')
  [ "${hooks_bad}" -eq 0 ] && echo "  ok: hooks/ 與 ~/.claude/scripts 一致"
  echo "  提示：執行 ./tests/hook-behavior-probe.sh 做行為級驗證（存在性檢查抓不到靜默失效）"
fi

echo "== Herdr 多代理執行環境 =="
# herdr/ 是 ~/.config/herdr-core/templates 的版控來源（T-025），亦負責偵測已退役檔（hc-gemini）殘留。
# 比對邏輯與佔位符代換只寫在 herdr/deploy.sh 一處，這裡只呼叫 --check；沒裝 herdr-core 時它會說明並 exit 0。
herdr_bad=0
if [ -x "${REPO_ROOT}/herdr/deploy.sh" ]; then
  if ! herdr_out="$("${REPO_ROOT}/herdr/deploy.sh" --check 2>&1)"; then
    herdr_bad=1
  fi
  printf '%s\n' "${herdr_out}" | sed 's/^\[ai-dev-workflow\]\[herdr\] /  /'
  [ "${herdr_bad}" -ne 0 ] && echo "  （執行 ./bootstrap/install.sh 同步）"
fi

echo "== 第三方工具（釘版）=="
# third_party/ 記錄第三方工具的釘版資訊（上游 repo／commit／SHA-256）。
# 實體檔案不在版控內，改以「釘版 + SHA-256 校驗」管理；
# 這裡比對本機實際安裝的檔案是否仍是釘版版本（漂移偵測）。
#
# T-018（dual-review F10）：manifest.env 改成**唯讀解析**，不再 `source`。
#   source 會執行程式碼：若 manifest 內含 `PATH=...`，後續的 shasum/awk 會被指向
#   偽造的执行檔 → 被竄改的檔案可以被回報成 ok。而且 set -u 下漏掉變數會讓整支
#   檢查腳本中止，後面的檢查都不再跑。
THIRD_PARTY_DIR="${REPO_ROOT}/third_party"
tp_bad=0
if [ -d "${THIRD_PARTY_DIR}" ]; then
  for mf in "${THIRD_PARTY_DIR}"/*/manifest.env; do
    [ -f "${mf}" ] || continue
    # 唯讀解析：逐行取 key=value，不執行內容
    tp_val() { sed -nE "s/^$1=//p" "${mf}" 2>/dev/null | head -1; }
    tp_name="$(tp_val NAME)"
    tp_target_name="$(tp_val TARGET)"
    tp_sha="$(tp_val SHA256)"
    tp_version="$(tp_val VERSION)"
    tp_path="${CLAUDE_DIR}/${tp_target_name}"
    if [ -z "${tp_target_name}" ] || [ -z "${tp_sha}" ]; then
      echo "  error: ${mf} 缺少 TARGET 或 SHA256（無法比對）"
      tp_bad=1
    elif [ ! -f "${tp_path}" ]; then
      echo "  skip: ${tp_name} 未安裝（選用）—— 需要時依 third_party/${tp_name}/PINNED_COMMIT.md 還原"
    else
      tp_cur="$(/usr/bin/shasum -a 256 "${tp_path}" 2>/dev/null | /usr/bin/awk '{print $1}')"
      if [ "${tp_cur}" = "${tp_sha}" ]; then
        echo "  ok: ${tp_name}（${tp_target_name}，${tp_version}）"
      else
        echo "  drift: ${tp_name} SHA-256 與釘版不符（${tp_cur:0:12}… vs ${tp_sha:0:12}…）"
        tp_bad=1
      fi
    fi
  done
fi

echo "== 全域 hook 註冊路徑 =="
# T-018（dual-review P-8）：settings.json 裡的 hook 路徑若指向不存在的檔案，
# 每次呼叫都是 exit 127（靜默零防護）——這正是 T-015/T-141 記錄過的失效型態。
# 存在性檢查抓不到「註冊了但目標不存在」，所以這裡補上。
hook_paths_bad=0
has_node=0
if command -v node >/dev/null 2>&1; then
  has_node=1
fi
if [ -f "${CLAUDE_DIR}/settings.json" ]; then
  python3 - "${CLAUDE_DIR}/settings.json" "${has_node}" <<'PY' || hook_paths_bad=1
import json, os, re, shlex, sys

# ponytail: stdlib: shlex 解析路徑、re.fullmatch 核對 matcher | upgrade if: 需支援 shell 複合命令的語法樹
# 另一份契約位於 bootstrap/install.sh；tests/hook-registration-test.sh HR-4 核對清單與判定函式一致性。
required = [
    ("PreToolUse", "Bash", "git-master-guard.sh"),
    ("PreToolUse", "Bash", "destructive-check.js"),
    ("PostToolUse", "Bash", "measurement-guard.sh"),
    ("PostToolUse", "Bash", "verify-check-hook.sh"),
    ("PostToolUse", "Bash", "context-monitor.sh"),
    ("PostToolUse", "Write", "ja-vocab-check-wrapper.sh"),
    ("PostToolUse", "Edit", "ja-vocab-check-wrapper.sh"),
    ("PostToolUse", "Write", "check-unicode-safety.js"),
    ("PostToolUse", "Edit", "check-unicode-safety.js"),
    ("PostToolUse", "Write", "context-monitor.sh"),
    ("PostToolUse", "Edit", "context-monitor.sh"),
    ("Stop", "", "claims-gate.sh"),
    ("SessionStart", "startup", "onboarding-auto-detect.sh"),
    ("SubagentStart", "", "agent-model-note.sh"),
]

def covers(matcher, tool):
    if matcher in (None, "", "*"):
        return True
    if not tool or not isinstance(matcher, str):
        return False
    try:
        return re.fullmatch(matcher, tool) is not None
    except re.error:
        return False

def registrations(data):
    entries = []
    for event, groups in (data.get("hooks") or {}).items():
        for group in groups or []:
            for hook in group.get("hooks") or []:
                if hook.get("type", "command") != "command":
                    continue
                tokens = shlex.split(hook.get("command") or "")
                if not tokens:
                    continue
                interpreted = os.path.basename(tokens[0]) in ("bash", "sh", "zsh", "node", "python", "python3")
                if interpreted:
                    # 依契約略過直譯器選項，第一個非選項參數才是腳本；不執行 command。
                    target = next((token for token in tokens[1:] if not token.startswith("-")), None)
                else:
                    # rtk hook claude 與參數內的腳本名稱不算註冊。
                    target = tokens[0] if "/" in tokens[0] else None
                if target:
                    entries.append((event, group.get("matcher"), target, interpreted))
    return entries

def needs_node(name):
    return name.endswith(".js")

path, has_node_arg = sys.argv[1:]
has_node = has_node_arg == "1"
try:
    with open(path, encoding="utf-8") as f:
        entries = registrations(json.load(f))
except Exception as e:
    print(f"  error: 無法解析 {path}: {e}")
    sys.exit(1)

bad = 0
for event, matcher, target, interpreted in entries:
    # 直譯器核對腳本存在即可；直接執行的絕對路徑仍須有執行權限。
    if not interpreted and not os.path.isabs(target):
        continue
    if not os.path.exists(os.path.expanduser(target) if interpreted else target):
        print(f"  missing: {event} → {target}（路徑不存在 → 每次呼叫 exit 127）")
        bad = 1
    elif not interpreted and not os.access(target, os.X_OK):
        print(f"  not-executable: {event} → {target}")
        bad = 1
    else:
        print(f"  ok: {event} → {os.path.basename(target)}")
for event, tool, name in required:
    if any(e == event and os.path.basename(target) == name and covers(matcher, tool)
           for e, matcher, target, interpreted in entries):
        print(f"  ok: {event}[{tool}] → {name}")
    elif not has_node and needs_node(name):
        print(f"  skip: [E_HOOK_UNREGISTERED 略過] {event}[{tool}] {name} 需要 Node.js，本機未安裝")
    else:
        print(f"  missing: [E_HOOK_UNREGISTERED] {event}[{tool}] 缺少 {name}")
        bad = 1
sys.exit(bad)
PY
elif [ -d "${CLAUDE_DIR}/scripts" ]; then
  echo "  missing: [E_SETTINGS_MISSING] 找不到 ${CLAUDE_DIR}/settings.json，全域護欄未註冊"
  hook_paths_bad=1
else
  echo "  skip: 尚未部署全域 hook（無 settings.json 與 scripts/）"
fi

echo "== git clean 防護 =="
# ~/.claude/skills 舊 repo 裡有 22 支本機專屬 skill 與 30 支指向本 repo 的 symlink，
# 全是「未被追蹤」項目：git clean -fd 會被 .gitignore 擋下，但 git clean -fdx 會
# 無視 .gitignore 把它們全刪掉且無法復原。防護靠 ~/.local/bin/git 的墊片攔截。
GUARD_TARGET="${HOME}/.local/bin/git"
LEGACY_SKILLS_DIR="${AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR:-${HOME}/.claude/skills}"
guard_bad=0
if [ -x "${GUARD_TARGET}" ] && grep -q "ai-dev-workflow git-clean-guard" "${GUARD_TARGET}" 2>/dev/null; then
  echo "  ok: clean 防護墊片已部署（${GUARD_TARGET}）"
elif [ -d "${LEGACY_SKILLS_DIR}/.git" ]; then
  echo "  missing: clean 防護墊片未部署（${GUARD_TARGET}）——在 ${LEGACY_SKILLS_DIR} 跑 git clean -fdx 會刪掉本機專屬 skill 與 symlink；執行 ./bootstrap/install.sh 修復"
  guard_bad=1
else
  echo "  skip: 本機沒有 ${LEGACY_SKILLS_DIR} 舊 repo，不需要防護墊片"
fi

echo "== 選用工具 =="
if command -v rtk >/dev/null 2>&1; then
  echo "  ok: rtk $(rtk --version 2>/dev/null | head -1)"
elif [ -f "${CLAUDE_DIR}/settings.json" ] && grep -qF "rtk hook" "${CLAUDE_DIR}/settings.json" 2>/dev/null; then
  echo "  warn: rtk 未安裝 —— settings.json 的 PreToolUse 是官方格式的「rtk hook claude」，rtk 不在時每次 Bash 呼叫會 exit 127；建議安裝 rtk（brew install rtk）或把該 hook 改回條件式寫法"
else
  echo "  skip: rtk 未安裝（選用）"
fi

echo "== Node.js =="
# T-023：PATH 上可能同時有多個 Node（本機實例：nvm v24／/usr/local v12／homebrew v20），
# 實際用到哪一個取決於呼叫端 PATH。供應鏈掃描器需要 18 以上（低於會 exit 2）。
# 便利性檢查、不列入 exit 1：已註冊的 node hook 在 v12 下仍有效（T-023 實測）。
# ponytail: native: which -a + node -p | upgrade if: 需要讀 .nvmrc／engines 等專案宣告的版本
MIN_NODE_MAJOR=18
if ! command -v node >/dev/null 2>&1; then
  echo "  warn: PATH 上沒有 node —— 供應鏈掃描器與 node hook 無法執行"
else
  node_rank=0
  # which -a 會因 PATH 重複列出同一路徑，awk 去重但保留順序
  while IFS= read -r node_bin; do
    node_rank=$((node_rank + 1))
    node_ver="$("${node_bin}" -p 'process.versions.node' 2>/dev/null || echo unknown)"
    node_major="${node_ver%%.*}"
    if [ "${node_rank}" -eq 1 ]; then node_label="PATH 第 1 順位，預設使用"; else node_label="PATH 第 ${node_rank} 順位"; fi
    if [ "${node_major}" -ge "${MIN_NODE_MAJOR}" ] 2>/dev/null; then
      echo "  ok: ${node_bin} v${node_ver}（${node_label}）"
    else
      echo "  warn: ${node_bin} v${node_ver}（${node_label}）低於 ${MIN_NODE_MAJOR}——呼叫端 PATH 若排到它，供應鏈掃描器會以 [E_NODE_VERSION] exit 2"
    fi
  done < <(which -a node | awk '!seen[$0]++')
fi
# 最小 PATH：登入 shell 還沒載入 rc 時的 PATH（/etc/paths＋/etc/paths.d，由 path_helper 產生）。
# 沒有 nvm 和 homebrew，用 `#!/usr/bin/env node` 的 hook 在這種環境只能靠 /usr/local/bin/node。
# 上面的清單看的是目前 shell 的 PATH；只要 nvm 排在前面，/usr/local/bin/node 斷掉也會顯示 ok，
# 所以這裡另外檢查（T-023 追加：node@20 停止支援後，入口改經 Homebrew 指向 node@24）。
# ponytail: native: /usr/libexec/path_helper | upgrade if: 需要模擬 launchd 給 GUI 程序的 PATH
if [ -x /usr/libexec/path_helper ]; then
  min_path="$(env -i /usr/libexec/path_helper -s | sed -nE 's/^PATH="([^"]*)".*/\1/p')"
  min_node="$(env -i PATH="${min_path}" /bin/sh -c 'command -v node' 2>/dev/null || true)"
  if [ -z "${min_node}" ]; then
    echo "  warn: 最小 PATH（path_helper）找不到 node —— 在這種環境啟動的 node hook 會 exit 127；檢查 /usr/local/bin/node 連結"
  else
    min_ver="$(env -i PATH="${min_path}" "${min_node}" -p 'process.versions.node' 2>/dev/null || echo unknown)"
    if [ "${min_ver%%.*}" -ge "${MIN_NODE_MAJOR}" ] 2>/dev/null; then
      echo "  ok: 最小 PATH（path_helper）→ ${min_node} v${min_ver}"
    else
      echo "  warn: 最小 PATH（path_helper）→ ${min_node} v${min_ver}，無法執行或低於 ${MIN_NODE_MAJOR}"
    fi
  fi
fi

echo "== Working tree =="
if [ -d "${REPO_ROOT}/.git" ]; then
  if [ -z "$(cd "${REPO_ROOT}" && git status --porcelain)" ]; then
    echo "  clean"
  else
    echo "  dirty (有未 commit 的變更)"
  fi
fi

echo "== Workflow version =="
cd "${REPO_ROOT}"
rev="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
# ponytail: stdlib: git describe --tags | upgrade if: 需要更精細的版本比對邏輯
tag="$(git describe --tags 2>/dev/null || echo unreleased)"
echo "  Workflow repo : $(basename "${REPO_ROOT}")"
echo "  Git revision  : ${rev}"
echo "  Git tag       : ${tag}"

# T-018（dual-review F7）：執行路徑有問題時要讓呼叫者看得到。
# hook 檔案與第三方釘版是「每次 session 都會執行」的東西，發現缺失／漂移卻 exit 0
# 等於沒有任何 CI 或 gate 看得到——改成有問題就 exit 1。
# （其餘段落如缺 PyYAML、workspace 不存在仍只提示不失敗，那些是便利性檢查。）
if [ "${rule_bad:-0}" -ne 0 ] || [ "${rule_modules_bad:-0}" -ne 0 ] || [ "${hooks_bad:-0}" -ne 0 ] || [ "${tp_bad:-0}" -ne 0 ] || [ "${hook_paths_bad:-0}" -ne 0 ] || [ "${guard_bad:-0}" -ne 0 ] || [ "${herdr_bad:-0}" -ne 0 ]; then
  echo ""
  echo "❌ 執行路徑有問題（hook 檔案／第三方釘版／hook 註冊路徑／Herdr 多代理／專案雙生規則／規則模組），請依上方訊息修復後重跑"
  exit 1
fi

# T-022：只有嚴格模式將開發依賴缺失或漂移列為失敗。
if [ "${strict_python_bad}" -ne 0 ]; then
  echo ""
  echo "❌ 專案 Python 環境未通過嚴格驗證，請依 README 明確建立或同步環境後重跑"
  exit 1
fi
