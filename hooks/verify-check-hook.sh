#!/bin/bash
# PostToolUse hook：git commit 後檢查驗收欄位與結案衛生。
# 注意：PostToolUse 的 exit 2 不會擋 commit（commit 已完成），只是讓 Claude 看到 stderr 警告；
# 輸出乾淨（無 ❌／⚠️ 且 checker exit 0）時維持靜默、exit 0。
set -euo pipefail
INPUT="$(cat)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# 共用主守衛的命令解析，頂層 cwd → 舊 tool_input.cwd → pwd，再套 cd／-C。
COMMIT_DIRS="$(printf '%s' "$INPUT" | bash "$SCRIPT_DIR/git-master-guard.sh" --commit-dirs 2>/dev/null)" || exit 0
HAS_WARNING=0
while IFS= read -r dir; do
  [ -n "$dir" ] || continue
  while [ ! -f "$dir/todo/todo.md" ] && [ "$dir" != / ]; do
    dir="$(dirname "$dir")"
  done
  TODO_FILE="$dir/todo/todo.md"
  [ -f "$TODO_FILE" ] || continue
  RC=0
  OUTPUT=$("$SCRIPT_DIR/verify-check.sh" "$TODO_FILE" 2>&1) || RC=$?
  HAS_MARK=0
  case "$OUTPUT" in
    *❌*|*⚠️*) HAS_MARK=1 ;;
  esac
  if [ "$RC" -ne 0 ] || [ "$HAS_MARK" -ne 0 ]; then
    HAS_WARNING=1
    printf '🔍 verify-check hook: 檢查 %s\n' "$TODO_FILE" >&2
    printf '\n⚠️  驗收或結案衛生提醒（commit 已完成，不阻擋）：\n%s\n' "$OUTPUT" >&2
    echo '💡 詳見 docs/specs/verify-spec.md' >&2
  fi
done <<< "$COMMIT_DIRS"
if [ "$HAS_WARNING" -ne 0 ]; then
  exit 2
fi
exit 0
