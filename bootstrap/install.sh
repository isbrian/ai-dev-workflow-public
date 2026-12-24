#!/usr/bin/env bash
# 冪等 bootstrap：symlink 流程類 skill、維護 CLAUDE.md 的 @import 行、同步 Codex（skill symlink＋AGENTS.md 規則區塊）、部署 Herdr 多代理執行環境、安裝 post-merge 與 pre-push hook。
#
# 用法：
#   ./bootstrap/install.sh                              # 離線：只建 symlink，未還原的 vendor 列入待辦
#   ./bootstrap/install.sh --with-vendors               # 新機器：先跑每個 vendor 的 restore.sh（需要網路），再建 symlink
#   ./bootstrap/install.sh --rule-modules=<all|none|清單> # 啟用或移除選用規則模組（zh-tw, dispatch-default, rule-enforcement, ponytail）
set -euo pipefail

ALL_RULE_MODULES=("zh-tw" "dispatch-default" "rule-enforcement" "ponytail")
WITH_VENDORS=0
RULE_MODULES_SPECIFIED=0
REQUESTED_RULE_MODULES=()

usage() {
  echo "用法：$0 [--with-vendors] [--rule-modules=<all|none|模組清單>]" >&2
  echo "可用規則模組：zh-tw, dispatch-default, rule-enforcement, ponytail" >&2
}

is_valid_rule_module() {
  case "$1" in
    zh-tw|dispatch-default|rule-enforcement|ponytail) return 0 ;;
    *) return 1 ;;
  esac
}

parse_rule_modules() {
  local raw="$1" trimmed rest part item seen=""
  local raw_items=()
  trimmed="$(printf '%s' "${raw}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  if [ -z "${trimmed}" ]; then
    echo "[ai-dev-workflow] 錯誤：--rule-modules 不可為空。可用模組：zh-tw, dispatch-default, rule-enforcement, ponytail" >&2
    exit 2
  fi
  REQUESTED_RULE_MODULES=()
  if [ "${trimmed}" = "all" ]; then
    REQUESTED_RULE_MODULES=("${ALL_RULE_MODULES[@]}")
    return 0
  fi
  if [ "${trimmed}" = "none" ]; then
    return 0
  fi
  rest="${raw}"
  while true; do
    case "${rest}" in
      *,*)
        part="${rest%%,*}"
        rest="${rest#*,}"
        raw_items+=("${part}")
        ;;
      *)
        raw_items+=("${rest}")
        break
        ;;
    esac
  done
  for item in "${raw_items[@]}"; do
    item="$(printf '%s' "${item}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    if [ -z "${item}" ]; then
      echo "[ai-dev-workflow] 錯誤：--rule-modules 包含空項目。可用模組：zh-tw, dispatch-default, rule-enforcement, ponytail" >&2
      exit 2
    fi
    if ! is_valid_rule_module "${item}"; then
      echo "[ai-dev-workflow] 錯誤：未知或不合法的規則模組「${item}」。可用模組：zh-tw, dispatch-default, rule-enforcement, ponytail" >&2
      exit 2
    fi
    case " ${seen} " in
      *" ${item} "*) ;;
      *) seen="${seen} ${item}" ;;
    esac
  done
  for item in "${ALL_RULE_MODULES[@]}"; do
    case " ${seen} " in
      *" ${item} "*) REQUESTED_RULE_MODULES+=("${item}") ;;
    esac
  done
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --with-vendors)
      WITH_VENDORS=1
      shift
      ;;
    --rule-modules=*)
      RULE_MODULES_SPECIFIED=1
      parse_rule_modules "${1#--rule-modules=}"
      shift
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLAUDE_DIR="${HOME}/.claude"
SKILLS_TARGET_DIR="${CLAUDE_DIR}/skills"
CLAUDE_MD="${CLAUDE_DIR}/CLAUDE.md"
IMPORT_MARKER="<!-- managed by ai-dev-workflow bootstrap -->"
IMPORT_LINE="@${REPO_ROOT}/rules/CLAUDE.md  ${IMPORT_MARKER}"
MODULE_MARKER_PREFIX="<!-- managed by ai-dev-workflow bootstrap: module="

echo "[ai-dev-workflow] repo root: ${REPO_ROOT}"

conflicts=()

# 1. Skill symlinks — 只枚舉 repo 內 skills/，絕不 glob 目標目錄的 *
# link_repo_skills <目標目錄> [備份目錄]：目標已有實體目錄時，有給備份目錄就移去備份後替換，否則列入 conflicts
link_repo_skills() {
  local target_dir="$1" backup_dir="${2:-}" skill_path name src target
  mkdir -p "${target_dir}"
  [ -d "${REPO_ROOT}/skills" ] || return 0
  for skill_path in "${REPO_ROOT}/skills"/*/; do
    [ -d "${skill_path}" ] || continue
    [ -f "${skill_path}SKILL.md" ] || continue
    name="$(basename "${skill_path}")"
    src="${REPO_ROOT}/skills/${name}"
    target="${target_dir}/${name}"

    if [ -L "${target}" ]; then
      if [ "$(readlink "${target}")" != "${src}" ]; then
        ln -sfn "${src}" "${target}"
        echo "[ai-dev-workflow] updated symlink: ${target}"
      fi
    elif [ -e "${target}" ]; then
      if [ -n "${backup_dir}" ]; then
        mkdir -p "${backup_dir}"
        mv "${target}" "${backup_dir}/${name}"
        ln -s "${src}" "${target}"
        echo "[ai-dev-workflow] replaced copy with symlink: ${target}（舊檔備份至 ${backup_dir}/${name}）"
      else
        conflicts+=("${name}")
      fi
    else
      ln -s "${src}" "${target}"
      echo "[ai-dev-workflow] created symlink: ${target}"
    fi
  done
}
link_repo_skills "${SKILLS_TARGET_DIR}"

# 1.5 Vendor skill symlinks — 第三方 skill，實體在 vendor/<name>/，由 vendor.env 宣告。
# upstream 本體不進版控（見各 vendor 的 PINNED_COMMIT.md），所以此處只負責建 symlink；
# 實體不存在時列入待還原清單，不自動 clone —— 保持 bootstrap 不需網路、可離線執行。
vendor_todo=()
vendor_failed=()
if [ -d "${REPO_ROOT}/vendor" ]; then
  for vendor_env in "${REPO_ROOT}/vendor"/*/vendor.env; do
    [ -f "${vendor_env}" ] || continue
    vendor_dir="$(dirname "${vendor_env}")"

    # 每輪先清空，避免上一個 vendor.env 的值殘留
    VENDOR_SKILL_NAME=""
    VENDOR_SKILL_PATH=""
    VENDOR_RESTORE_SCRIPT=""
    # shellcheck source=/dev/null
    . "${vendor_env}"
    [ -n "${VENDOR_SKILL_NAME}" ] || continue
    [ -n "${VENDOR_SKILL_PATH}" ] || continue

    if [ "${WITH_VENDORS}" -eq 1 ]; then
      echo "[ai-dev-workflow] 還原 vendor：${VENDOR_SKILL_NAME}"
      # 單一 vendor 失敗不中止整支腳本：後面的 @import 與 hook 在新機器上一樣要裝好
      if ! "${vendor_dir}/${VENDOR_RESTORE_SCRIPT:-restore.sh}"; then
        vendor_failed+=("${VENDOR_SKILL_NAME}")
        continue
      fi
    fi

    vsrc="${vendor_dir}/${VENDOR_SKILL_PATH}"
    vtarget="${SKILLS_TARGET_DIR}/${VENDOR_SKILL_NAME}"

    if [ ! -d "${vsrc}" ]; then
      vendor_todo+=("${VENDOR_SKILL_NAME} → ${vendor_dir}/${VENDOR_RESTORE_SCRIPT:-restore.sh}")
      continue
    fi

    if [ -L "${vtarget}" ]; then
      vcurrent="$(readlink "${vtarget}")"
      if [ "${vcurrent}" != "${vsrc}" ]; then
        ln -sfn "${vsrc}" "${vtarget}"
        echo "[ai-dev-workflow] updated vendor symlink: ${VENDOR_SKILL_NAME}"
      fi
    elif [ -e "${vtarget}" ]; then
      conflicts+=("${VENDOR_SKILL_NAME}")
    else
      ln -s "${vsrc}" "${vtarget}"
      echo "[ai-dev-workflow] created vendor symlink: ${VENDOR_SKILL_NAME}"
    fi
  done
fi

if [ "${#vendor_todo[@]}" -gt 0 ]; then
  echo "[ai-dev-workflow] 以下 vendor skill 尚未還原（upstream 不在版控內）："
  for v in "${vendor_todo[@]}"; do
    echo "  - ${v}"
  done
  echo "[ai-dev-workflow] 執行 ./bootstrap/install.sh --with-vendors 一次還原全部（需要網路）。"
fi

if [ "${#vendor_failed[@]}" -gt 0 ]; then
  echo "[ai-dev-workflow] 以下 vendor 的 restore.sh 失敗，未建立／更新 symlink（原因見上方輸出）："
  for v in "${vendor_failed[@]}"; do
    echo "  - ${v}"
  done
fi

if [ "${#conflicts[@]}" -gt 0 ]; then
  echo "[ai-dev-workflow] 衝突：以下路徑已存在真實檔案／目錄，不會被覆蓋："
  for c in "${conflicts[@]}"; do
    echo "  - ${SKILLS_TARGET_DIR}/${c}"
  done
  echo "[ai-dev-workflow] 處置方式見 docs/troubleshooting.md，處理後重跑本腳本。"
fi

# 1.8 全域 hook 腳本部署：hooks/ → ~/.claude/scripts/
# 冪等：目標不存在 → 複製；內容相同 → 不動；內容不同 → 先備份再覆蓋。
# 這批腳本先前只存在於本機 ~/.claude/scripts/，沒有版控來源，改壞了沒有 diff。
# 收錄範圍與理由見 hooks/README.md。
HOOKS_SRC_DIR="${REPO_ROOT}/hooks"
HOOKS_TARGET_DIR="${CLAUDE_DIR}/scripts"
if [ -d "${HOOKS_SRC_DIR}" ]; then
  mkdir -p "${HOOKS_TARGET_DIR}"
  hook_backup_dir="${CLAUDE_DIR}/backups/hooks/$(date +%F)"
  while IFS= read -r src; do
    rel="${src#"${HOOKS_SRC_DIR}/"}"
    target="${HOOKS_TARGET_DIR}/${rel}"
    mkdir -p "$(dirname "${target}")"
    if [ ! -e "${target}" ]; then
      cp "${src}" "${target}"
      chmod +x "${target}"
      echo "[ai-dev-workflow] deployed hook: ${target}"
    elif cmp -s "${src}" "${target}"; then
      :
    else
      mkdir -p "${hook_backup_dir}/$(dirname "${rel}")"
      cp -p "${target}" "${hook_backup_dir}/${rel}"
      cp "${src}" "${target}"
      chmod +x "${target}"
      echo "[ai-dev-workflow] updated hook: ${target}（舊檔備份至 ${hook_backup_dir}/${rel}）"
    fi
  done < <(find "${HOOKS_SRC_DIR}" -type f ! -name '*.md')
fi

# T-028：只讀取設定並警告；無論缺漏、JSON 錯誤或 Python 失敗都不改變部署退出碼。
has_node=0
if command -v node >/dev/null 2>&1; then
  has_node=1
fi
if ! python3 - "${CLAUDE_DIR}/settings.json" "${HOOKS_TARGET_DIR}" "${has_node}" <<'PY'
import json, os, re, shlex, sys

# ponytail: stdlib: shlex 解析路徑、re.fullmatch 核對 matcher | upgrade if: 需支援 shell 複合命令的語法樹
# 另一份契約位於 scripts/verify-environment.sh；tests/hook-registration-test.sh HR-4 核對清單與判定函式一致性。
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

path, scripts, has_node_arg = sys.argv[1:]
has_node = has_node_arg == "1"
try:
    with open(path, encoding="utf-8") as f:
        entries = registrations(json.load(f))
except Exception as e:
    print(f"[ai-dev-workflow] 警告：無法讀取護欄設定 {path}：{e}")
    entries = []
for event, matcher, target, interpreted in entries:
    # 與 verify 相同：直譯器只檢查腳本存在；部署階段一律只印警告。
    if not interpreted and not os.path.isabs(target):
        continue
    if not os.path.exists(os.path.expanduser(target) if interpreted else target):
        print(f"[ai-dev-workflow] 警告：missing: {event} → {target}（路徑不存在）")
    elif not interpreted and not os.access(target, os.X_OK):
        print(f"[ai-dev-workflow] 警告：not-executable: {event} → {target}")
missing = [(event, tool, name) for event, tool, name in required
           if (has_node or not needs_node(name))
           and not any(e == event and os.path.basename(target) == name and covers(matcher, tool)
                       for e, matcher, target, interpreted in entries)]
if not has_node:
    skipped_node = list(dict.fromkeys(
        name for event, tool, name in required
        if needs_node(name)
        and not any(e == event and os.path.basename(target) == name and covers(matcher, tool)
                    for e, matcher, target, interpreted in entries)
    ))
    if skipped_node:
        print(f"[ai-dev-workflow] 警告：未偵測到 node，以下 hook 需要 Node.js，暫不建議註冊：{'、'.join(skipped_node)}（安裝 Node.js 後重跑 install.sh 會再提示）")
if missing:
    print("[ai-dev-workflow] 警告：~/.claude/settings.json 缺少以下護欄註冊（腳本已部署但不會被觸發）：")
    patch = {}
    for event, tool, name in missing:
        print(f"  - {event}[{tool}] 缺少 {name}")
        patch.setdefault(event, []).append({
            "matcher": tool,
            "hooks": [{"type": "command", "command": shlex.quote(os.path.join(scripts, name))}],
        })
    print("請取得使用者授權後，將下列 JSON 的缺漏項合併至既有 hooks（保留其他設定）：")
    print(json.dumps({"hooks": patch}, ensure_ascii=False, indent=2))
    print("補齊後執行 ./scripts/verify-environment.sh 驗證；本次未改寫 settings.json。")
PY
then
  echo "[ai-dev-workflow] 警告：護欄註冊檢查無法完成，請執行 ./scripts/verify-environment.sh 驗證。"
fi

# 1.9 git clean 防護墊片：擋住在 ~/.claude/skills 舊 repo 裡的破壞性 git clean
# 那個 repo 的工作樹含 22 支本機專屬 skill 與 30 支指向本 repo 的 symlink，
# 全是「未被追蹤」項目——git clean -fdx 會無視 .gitignore 把它們全刪掉且無法復原。
# 墊片只攔截「那個 repo ＋ clean ＋ 非 dry-run」，其他 git 呼叫原樣轉交。
GUARD_SRC="${REPO_ROOT}/scripts/guards/git-clean-guard.sh"
GUARD_TARGET_DIR="${HOME}/.local/bin"
GUARD_TARGET="${GUARD_TARGET_DIR}/git"
LEGACY="${AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR:-${HOME}/.claude/skills}"
if [ -f "${GUARD_SRC}" ]; then
  if [ ! -d "${LEGACY}/.git" ]; then
    echo "[ai-dev-workflow] 本機沒有 ${LEGACY} 舊 git repo，不部署 git clean 防護墊片"
  else
    mkdir -p "${GUARD_TARGET_DIR}"
    if [ -e "${GUARD_TARGET}" ] && ! grep -q "ai-dev-workflow git-clean-guard" "${GUARD_TARGET}" 2>/dev/null; then
      # 該路徑已被其他程式的 git 使用，不覆蓋（避免影響使用者的其他設定）
      echo "[ai-dev-workflow] ${GUARD_TARGET} 已被其他檔案占用，未部署 clean 防護墊片（請手動確認）"
    else
      cp "${GUARD_SRC}" "${GUARD_TARGET}"
      chmod +x "${GUARD_TARGET}"
      echo "[ai-dev-workflow] 已部署 git clean 防護墊片：${GUARD_TARGET}"
    fi
  fi
fi

# 1.10 Herdr 多代理執行環境（T-025）：herdr/ → ~/.config/herdr-core/templates/（並清理已退役檔）
# 沒裝 herdr-core 的機器由 deploy.sh 自行略過並說明；部署失敗不中止整支 bootstrap。
if [ -x "${REPO_ROOT}/herdr/deploy.sh" ]; then
  "${REPO_ROOT}/herdr/deploy.sh" || echo "[ai-dev-workflow] Herdr 多代理部署失敗（見上方訊息），其餘步驟繼續"
fi

# 2. @import 維護：不存在就追加；存在但路徑不同就原地覆寫；已正確則不動
mkdir -p "${CLAUDE_DIR}"
touch "${CLAUDE_MD}"
if grep -qF "${IMPORT_MARKER}" "${CLAUDE_MD}"; then
  if ! grep -qF "${IMPORT_LINE}" "${CLAUDE_MD}"; then
    tmp="$(mktemp)"
    # ponytail: one-liner: awk 比對 marker 整行取代 | upgrade if: 需要處理同檔內多個 marker 行合併
    awk -v new="${IMPORT_LINE}" -v marker="${IMPORT_MARKER}" \
      'index($0, marker) { print new; next } { print }' \
      "${CLAUDE_MD}" > "${tmp}"
    mv "${tmp}" "${CLAUDE_MD}"
    echo "[ai-dev-workflow] 已更新 @import 行（repo 路徑變更）"
  fi
else
  printf '\n%s\n' "${IMPORT_LINE}" >> "${CLAUDE_MD}"
  echo "[ai-dev-workflow] 已於 ${CLAUDE_MD} 追加 @import 行"
fi

# 2.2 選用規則模組 @import 維護（T-072）：以現有帶標記行判定已啟用狀態，未帶參數時保留並更新路徑
read_enabled_rule_modules() {
  local claude_md="$1" line mod seen=""
  [ -f "${claude_md}" ] || return 0
  while IFS= read -r line || [ -n "${line}" ]; do
    case "${line}" in
      *"${MODULE_MARKER_PREFIX}"*" -->"*)
        mod="${line#*"${MODULE_MARKER_PREFIX}"}"
        mod="${mod%% -->*}"
        if is_valid_rule_module "${mod}"; then
          case " ${seen} " in
            *" ${mod} "*) ;;
            *) seen="${seen} ${mod}" ;;
          esac
        fi
        ;;
    esac
  done < "${claude_md}"
  for mod in "${ALL_RULE_MODULES[@]}"; do
    case " ${seen} " in
      *" ${mod} "*) printf '%s\n' "${mod}" ;;
    esac
  done
}

ACTIVE_RULE_MODULES=()
if [ "${RULE_MODULES_SPECIFIED}" -eq 1 ]; then
  ACTIVE_RULE_MODULES=(${REQUESTED_RULE_MODULES[@]+"${REQUESTED_RULE_MODULES[@]}"})
else
  while IFS= read -r mod; do
    [ -n "${mod}" ] && ACTIVE_RULE_MODULES+=("${mod}")
  done < <(read_enabled_rule_modules "${CLAUDE_MD}")
fi

module_block=""
for mod in ${ACTIVE_RULE_MODULES[@]+"${ACTIVE_RULE_MODULES[@]}"}; do
  module_block="${module_block}@${REPO_ROOT}/rules/modules/${mod}.md  ${MODULE_MARKER_PREFIX}${mod} -->"$'\n'
done

tmp="$(mktemp)"
# ponytail: one-liner: awk 經 ENVIRON 讀多行模組清單（macOS BSD awk 的 -v 不允許含換行） | upgrade if: 模組行需保留使用者自訂排序
AI_DEV_WORKFLOW_MODULE_BLOCK="${module_block}" awk -v core="${IMPORT_LINE}" -v prefix="${MODULE_MARKER_PREFIX}" '
  index($0, prefix) { next }
  {
    print
    if (!inserted && $0 == core) {
      printf "%s", ENVIRON["AI_DEV_WORKFLOW_MODULE_BLOCK"]
      inserted = 1
    }
  }
' "${CLAUDE_MD}" > "${tmp}"
if ! cmp -s "${tmp}" "${CLAUDE_MD}"; then
  mv "${tmp}" "${CLAUDE_MD}"
  if [ "${#ACTIVE_RULE_MODULES[@]}" -gt 0 ]; then
    echo "[ai-dev-workflow] 已更新規則模組 @import：${ACTIVE_RULE_MODULES[*]}"
  else
    echo "[ai-dev-workflow] 已移除所有規則模組 @import"
  fi
else
  rm -f "${tmp}"
fi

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

# 2.5 Codex 與 Antigravity（~/.codex／~/.gemini 存在才分別處理）。repo 為真相來源（2026-10-24 / T-067）
# Codex 讀 ~/.codex/AGENTS.md、Antigravity（agy CLI／IDE）與 Gemini CLI 讀 ~/.gemini/GEMINI.md；
# 兩者皆不展開 Claude 式單純 @/path，故統一寫入帶來源 SHA-256 的受管內文區塊，區塊外內容保留不動，來源未變即略過。
CODEX_DIR="${HOME}/.codex"
CODEX_MD="${CODEX_DIR}/AGENTS.md"
GEMINI_DIR="${HOME}/.gemini"
GEMINI_MD="${GEMINI_DIR}/GEMINI.md"
AGY_RULE_MAX_BYTES=24000

# sync_managed_block <目標檔> <BEGIN 前綴> <END 行> <來源檔> <區塊開頭說明> [單檔位元組上限]
sync_managed_block() {
  local target_md="$1" begin="$2" end="$3" src="$4" note="$5" max_bytes="${6:-0}" sha tmp new_size
  sha="$(shasum -a 256 "${src}" | cut -d' ' -f1)"
  touch "${target_md}"
  grep -qF "${begin} sha256=${sha}" "${target_md}" && return 0
  tmp="$(mktemp)"
  # ponytail: one-liner: awk 刪除同一 BEGIN～END 舊區塊，空行延後輸出以免檔尾空行逐次累積 | upgrade if: 區塊需要固定排序
  awk -v b="${begin}" -v e="${end}" '
    index($0, b) == 1 { skip = 1 }
    !skip { if ($0 ~ /^[[:space:]]*$/) blank = blank "\n"; else { printf "%s%s\n", blank, $0; blank = "" } }
    index($0, e) == 1 { skip = 0 }' \
    "${target_md}" > "${tmp}"
  if [ -s "${tmp}" ]; then
    printf '\n' >> "${tmp}"
  fi
  {
    printf '%s sha256=%s（%s）-->\n' "${begin}" "${sha}" "${note}"
    cat "${src}"
    printf '\n%s\n' "${end}"
  } >> "${tmp}"
  if [ "${max_bytes}" -gt 0 ]; then
    new_size="$(wc -c < "${tmp}" | tr -d ' ')"
    if [ "${new_size}" -gt "${max_bytes}" ]; then
      echo "[ai-dev-workflow] 警告：${target_md} 寫入後達 ${new_size} bytes，超過單檔規則上限 ${max_bytes} bytes（可能被截斷）"
    fi
  fi
  mv "${tmp}" "${target_md}"
  echo "[ai-dev-workflow] 已同步 ${src} 至 ${target_md}"
}

RULES_BUNDLE_TMP=""
if [ -d "${CODEX_DIR}" ] || [ -d "${GEMINI_DIR}" ]; then
  link_repo_skills "${HOME}/.agents/skills" "${HOME}/.agents/backup/$(date +%F)_bootstrap"
  RULES_BUNDLE_TMP="$(mktemp)"
  trap 'rm -f "${RULES_BUNDLE_TMP:-}"' EXIT
  build_rules_bundle "${RULES_BUNDLE_TMP}" "${REPO_ROOT}" ${ACTIVE_RULE_MODULES[@]+"${ACTIVE_RULE_MODULES[@]}"}
fi

if [ -d "${CODEX_DIR}" ]; then
  sync_managed_block "${CODEX_MD}" "<!-- BEGIN ai-dev-workflow rules" "<!-- END ai-dev-workflow rules -->" \
    "${RULES_BUNDLE_TMP}" \
    "由 bootstrap 產生；請改 ${REPO_ROOT}/rules/ 後重跑 install.sh，勿直接編輯"
  # ~/.agents/AGENTS.md 不在 Codex 的指令探索路徑內（只有 ~/.agents/skills 會被掃描），同樣以區塊帶入
  if [ -f "${HOME}/.agents/AGENTS.md" ]; then
    sync_managed_block "${CODEX_MD}" "<!-- BEGIN ~/.agents/AGENTS.md" "<!-- END ~/.agents/AGENTS.md -->" \
      "${HOME}/.agents/AGENTS.md" \
      "由 bootstrap 產生；內文的 rules/、skills/、INDEX.md 皆相對於 ${HOME}/.agents/；請改 ~/.agents/AGENTS.md 後重跑 install.sh"
  fi
fi

if [ -d "${GEMINI_DIR}" ]; then
  sync_managed_block "${GEMINI_MD}" "<!-- BEGIN ai-dev-workflow rules" "<!-- END ai-dev-workflow rules -->" \
    "${RULES_BUNDLE_TMP}" \
    "由 bootstrap 產生；請改 ${REPO_ROOT}/rules/ 後重跑 install.sh，勿直接編輯" \
    "${AGY_RULE_MAX_BYTES}"
fi

# 3. git hooks（post-merge、pre-push）
if [ -d "${REPO_ROOT}/.git" ]; then
  mkdir -p "${REPO_ROOT}/.git/hooks"
  chmod +x "${REPO_ROOT}/scripts/hooks/post-merge"
  ln -sfn "${REPO_ROOT}/scripts/hooks/post-merge" "${REPO_ROOT}/.git/hooks/post-merge"
  echo "[ai-dev-workflow] post-merge hook 已安裝"

  PRE_PUSH_SRC="${REPO_ROOT}/scripts/hooks/pre-push"
  PRE_PUSH_TARGET="${REPO_ROOT}/.git/hooks/pre-push"
  if [ -f "${PRE_PUSH_SRC}" ]; then
    chmod +x "${PRE_PUSH_SRC}"
    if [ -L "${PRE_PUSH_TARGET}" ] && [ "$(readlink "${PRE_PUSH_TARGET}")" = "${PRE_PUSH_SRC}" ]; then
      ln -sfn "${PRE_PUSH_SRC}" "${PRE_PUSH_TARGET}"
      echo "[ai-dev-workflow] pre-push hook 已安裝"
    elif [ -e "${PRE_PUSH_TARGET}" ] || [ -L "${PRE_PUSH_TARGET}" ]; then
      echo "[ai-dev-workflow] 警告：${PRE_PUSH_TARGET} 已存在且非指向本 repo 的 pre-push hook，未覆蓋（請手動確認）"
    else
      ln -sfn "${PRE_PUSH_SRC}" "${PRE_PUSH_TARGET}"
      echo "[ai-dev-workflow] pre-push hook 已安裝"
    fi
  fi
fi

# 4. 全區工單 workspace.yaml：不存在就產一份預設（已存在絕不覆寫）
WORKSPACE_FILE="${CLAUDE_DIR}/workspace.yaml"
if [ ! -e "${WORKSPACE_FILE}" ]; then
  cat > "${WORKSPACE_FILE}" <<'YAML'
# 全區工單編排檔：dispatch-tools.py services / ui --workspace 讀這份。
# schema 定義見 skills/dispatch-task-execution/SKILL.md §workspace.yaml schema
# 這個檔案是本機設定（裡面是絕對路徑），不進版控。
repos:
  - name: ai-dev-workflow
    path: /請改成你的專案絕對路徑
YAML
  echo "[ai-dev-workflow] 已建立 ${WORKSPACE_FILE}（請填入實際專案路徑）"
fi

echo "[ai-dev-workflow] bootstrap 完成，執行 ./scripts/verify-environment.sh 確認狀態"

if [ "${#conflicts[@]}" -gt 0 ] || [ "${#vendor_failed[@]}" -gt 0 ]; then
  exit 1
fi
