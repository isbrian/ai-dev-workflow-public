#!/usr/bin/env bash
# Herdr 多代理執行環境部署：herdr/templates/*.md → ~/.config/herdr-core/templates/、herdr/bin/* → ~/.local/bin/
# 並自動備份移除已退役檔案（hc-gemini、web-gemini.md、web-gemini-pool.md；無 agy 時亦移除 rd-gemini.md）。
#
# 用法：
#   herdr/deploy.sh           # 部署（install.sh 會呼叫）
#   herdr/deploy.sh --check   # 只比對，不寫入（verify-environment.sh 會呼叫）；有落差或殘留已退役檔 exit 1
#
# 冪等規則同 hooks/：目標不存在 → 寫入；內容（與執行檔權限）相同 → 不動；內容或權限不同 → 先備份再覆蓋。
# 用副本不用 symlink：本 repo 在外接碟，未掛載時 symlink 會讓所有角色一起失效（同 hooks/README.md 理由）。
#
# 機器相關路徑在範本正本中以佔位符表示，部署時代換（herdr/bin/* 不經代換直接複製）：
#   __HOME__  → $HOME
set -euo pipefail

MODE=deploy
case "${1:-}" in
  "") ;;
  --check) MODE=check ;;
  *) echo "用法：$0 [--check]" >&2; exit 2 ;;
esac

HERDR_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HC_BIN="${HC_BIN:-${HOME}/.local/bin/hc}"
TEMPLATES_TARGET="${HOME}/.config/herdr-core/templates"
BIN_TARGET="${HOME}/.local/bin"
BACKUP_DIR="${HOME}/.claude/backups/herdr/$(date +%F)"
PREFIX="[ai-dev-workflow][herdr]"

if [ ! -x "${HC_BIN}" ]; then
  echo "${PREFIX} 未偵測到 herdr-core（${HC_BIN}），略過 Herdr 多代理部署。安裝 herdr-core 後重跑 install.sh 即可。"
  exit 0
fi

HAS_AGY=0
if [ -n "${AGY_BIN:-}" ]; then
  if [ -x "${AGY_BIN}" ] && [ ! -d "${AGY_BIN}" ]; then HAS_AGY=1; fi
else
  agy_found="$(command -v agy 2>/dev/null || true)"
  if [ -n "${agy_found}" ] && [ -x "${agy_found}" ] && [ ! -d "${agy_found}" ]; then HAS_AGY=1; fi
fi

render() {
  # ponytail: native: sed 代換佔位符 | upgrade if: 佔位符超過 3 個或路徑可能含 '|'，改用專用模板工具
  sed -e "s|__HOME__|${HOME}|g" "$1"
}

drift=0
sync_one() {
  local rendered="$1" target="$2" executable="$3" name
  name="$(basename "${target}")"
  if [ -e "${target}" ] && cmp -s "${rendered}" "${target}"; then
    if [ "${executable}" != 1 ] || [ -x "${target}" ]; then
      return 0
    fi
  fi
  if [ "${MODE}" = check ]; then
    if [ -e "${target}" ]; then
      if cmp -s "${rendered}" "${target}" && [ "${executable}" = 1 ] && [ ! -x "${target}" ]; then
        echo "${PREFIX} 權限落差：${target} 缺少可執行權限 +x（重跑 install.sh 會修復）"
      else
        echo "${PREFIX} 落差：${target} 與 repo 正本不同（重跑 install.sh 會備份後覆蓋）"
      fi
    else
      echo "${PREFIX} 缺少：${target}"
    fi
    drift=1
    return 0
  fi
  mkdir -p "$(dirname "${target}")"
  if [ -e "${target}" ]; then
    mkdir -p "${BACKUP_DIR}"
    cp -p "${target}" "${BACKUP_DIR}/${name}"
    echo "${PREFIX} updated: ${target}（舊檔備份至 ${BACKUP_DIR}/${name}）"
  else
    echo "${PREFIX} deployed: ${target}"
  fi
  cp "${rendered}" "${target}"
  if [ "${executable}" = 1 ]; then chmod +x "${target}"; fi
}

remove_retired() {
  local target="$1" name
  [ -e "${target}" ] || [ -L "${target}" ] || return 0
  name="$(basename "${target}")"
  if [ "${MODE}" = check ]; then
    echo "${PREFIX} 殘留已退役檔案：${target}（重跑 install.sh 會備份後移除）"
    drift=1
    return 0
  fi
  mkdir -p "${BACKUP_DIR}"
  cp -p "${target}" "${BACKUP_DIR}/${name}" 2>/dev/null || true
  rm -f "${target}"
  echo "${PREFIX} removed retired: ${target}（舊檔備份至 ${BACKUP_DIR}/${name}）"
}

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

tmpl_count=0
for src in "${HERDR_SRC}"/templates/*.md; do
  [ -f "${src}" ] || continue
  name="$(basename "${src}")"
  if [ "${name}" = "rd-gemini.md" ] && [ "${HAS_AGY}" = 0 ]; then
    echo "${PREFIX} 未偵測到 agy，略過 rd-gemini（Leader 將直接使用 rd-codex）。安裝 agy 後重跑 install.sh 即可啟用。"
    continue
  fi
  tmpl_count=$((tmpl_count + 1))
  render "${src}" > "${tmp}/${name}"
  sync_one "${tmp}/${name}" "${TEMPLATES_TARGET}/${name}" 0
done

bin_count=0
for src in "${HERDR_SRC}"/bin/*; do
  [ -f "${src}" ] || continue
  case "$(basename "${src}")" in .*) continue ;; esac
  bin_count=$((bin_count + 1))
  sync_one "${src}" "${BIN_TARGET}/$(basename "${src}")" 1
done

# 2026-11-27 退役 hc-gemini 包裝腳本（rd-gemini 已於 2026-11-29 改以 agy 重新啟用，舊版 rd-gemini.md 走 sync_one 備份覆蓋）
remove_retired "${BIN_TARGET}/hc-gemini"
# 2026-12-24 退役 web-gemini 與 web-gemini-pool 範本（公開版移除 web-gemini-bridge 依賴）
remove_retired "${TEMPLATES_TARGET}/web-gemini.md"
remove_retired "${TEMPLATES_TARGET}/web-gemini-pool.md"
if [ "${HAS_AGY}" = 0 ]; then
  remove_retired "${TEMPLATES_TARGET}/rd-gemini.md"
fi

if [ "${MODE}" = check ]; then
  if [ "${drift}" = 0 ]; then echo "${PREFIX} ok: ${tmpl_count} 個 template 與 ${bin_count} 個工具皆與 repo 正本一致（無退役殘留檔）"; fi
  exit "${drift}"
fi
