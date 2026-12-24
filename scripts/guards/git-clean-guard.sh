#!/bin/sh
# ai-dev-workflow git-clean-guard — git 的安全墊片（shim）
#
# 目的：阻止在 ~/.claude/skills 這個舊 repo 內執行**破壞性**的 git clean。
#
# 為什麼需要：這個 repo 的工作樹裡有 22 支本機專屬 skill 與 30 支指向
# ai-dev-workflow 的 symlink，它們都是「未被追蹤」的項目——
#   git clean -fd   → 會被 .gitignore 擋下（ignore 清單已包含這些路徑）
#   git clean -fdx  → -x 會無視 .gitignore，把以上全部刪掉，且無法復原
# 這個 repo 沒有 remote，誤刪等於本機永久失去這些 skill。
#
# 行為：
#   - 目標是舊 skills repo 且指令是 git clean → 放行 dry-run（-n／--dry-run），
#     其餘（-fd／-fdx／-f）一律擋下並 exit 1
#   - 其他所有 git 呼叫、其他 repo 的 git clean → 原樣轉交真實 git
#
# 刻意保留的繞道（真的要清理時用）：
#   /usr/bin/git clean -fdx      （直接呼叫真實執行檔，繞過本墊片）
#   移除本防護：rm ~/.local/bin/git
#
# 這個墊片不改變任何 git 行為，只在「那個 repo ＋ clean ＋ 非 dry-run」這一格出手。

# --- 設定 -------------------------------------------------------------------
# 受保護的舊 repo（可用環境變數覆寫）
GUARD_REPO="${AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR:-${HOME}/.claude/skills}"

# 真實 git：跳過本墊片自身，取第一個可用的系統 git
REAL_GIT=""
for candidate in /usr/bin/git /opt/homebrew/bin/git /usr/local/bin/git /bin/git; do
  if [ -x "${candidate}" ]; then
    REAL_GIT="${candidate}"
    break
  fi
done
if [ -z "${REAL_GIT}" ]; then
  echo "[guard] 找不到系統 git 執行檔，無法轉交 git 呼叫" >&2
  exit 127
fi

# --- 掃描參數：找出子命令（第一個非選項參數）與 -C 指定的路徑 ----------------
sub=""
scope=""
prev=""
for arg in "$@"; do
  if [ "${prev}" = "-C" ]; then
    scope="${arg}"
    prev=""
    continue
  fi
  if [ "${prev}" = "-c" ]; then
    prev=""
    continue
  fi
  case "${arg}" in
    -*) prev="${arg}" ;;
    *) sub="${arg}"; break ;;
  esac
done

# --- 攔截 -------------------------------------------------------------------
if [ "${sub}" = "clean" ]; then
  # 只有 "clean" 而沒有任何選項 → 交給 git 自己回報 requireForce 訊息，不要擋
  if [ "$#" -le 1 ]; then
    exec "${REAL_GIT}" "$@"
  fi

  if [ -n "${scope}" ]; then
    top="$("${REAL_GIT}" -C "${scope}" rev-parse --show-toplevel 2>/dev/null)"
  else
    top="$("${REAL_GIT}" rev-parse --show-toplevel 2>/dev/null)"
  fi

  if [ -n "${top}" ] && [ "${top}" = "${GUARD_REPO}" ]; then
    dry=0
    for arg in "$@"; do
      case "${arg}" in
        --dry-run) dry=1 ;;
        --*) : ;;          # 其他長選項不參與判斷（避免 --exclude=xxx 誤判）
        -?*) case "${arg}" in *n*) dry=1 ;; esac ;;
      esac
    done
    if [ "${dry}" -eq 0 ]; then
      printf '%s\n' "[guard] 已在 ${GUARD_REPO} 停用破壞性的 git clean。" >&2
      printf '%s\n' "[guard] 這個工作樹含 22 支本機專屬 skill 與 30 支指向 ai-dev-workflow 的 symlink，都是未追蹤項目；git clean -fdx 會連 .gitignore 一起無視，誤刪無法復原。" >&2
      printf '%s\n' "[guard] 想先看會被刪什麼：git clean -nd（唯讀）。真的要刪請直接呼叫 ${REAL_GIT}（繞過本防護），並確認你知道自己在刪什麼。" >&2
      exit 1
    fi
  fi
fi

exec "${REAL_GIT}" "$@"
