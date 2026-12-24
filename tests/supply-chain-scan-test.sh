#!/usr/bin/env bash
# supply-chain-scan-test.sh — scan-supply-chain-iocs.js 的行為測試
#
# 這個掃描器不是 hook（由特定流程手動呼叫），所以不放進 hook-behavior-probe.sh。
# 它的結束碼語意：0 = 無發現、1 = 有發現、2 = 執行錯誤。
#
# 情境：
#   1. 乾淨目錄            → exit 0
#   2. 含已知惡意套件版本  → exit 1
#   3. 惡意案例的 JSON 輸出有 findings（不是只有 exit code 對就過關）
#   4. --help              → exit 0
#   5. 近似但非 IOC 的版本 → exit 0（負向案例：掃描器比對「套件＋版本」，
#                           不是只看套件名，否則乾淨版本會被誤報）
#   6. repo 版掃描器 × 惡意目錄 → exit 1（兩個來源的實作不能漂移）
#   7. repo 版掃描器 × 乾淨目錄 → exit 0
#   8. 模擬舊版 Node（全域版）→ exit 2 ＋ [E_NODE_VERSION]（T-023：舊版原本 exit 1，
#      跟「有發現」撞碼，乾淨目錄也會被當成掃到惡意套件）
#   9. 模擬舊版 Node（repo 版）→ 同上
#
# 前置檢查（T-023）：PATH 上的 node 低於 18 就直接 exit 2，不跑情境——
#   否則在舊版下會得到看似部分通過、其實無效的結果。
#
# 用法：./tests/supply-chain-scan-test.sh [掃描器路徑]
#   預設測 ~/.claude/scripts/scan-supply-chain-iocs.js
set -uo pipefail

SCANNER="${1:-${HOME}/.claude/scripts/scan-supply-chain-iocs.js}"
REPO_SCANNER="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/hooks/scan-supply-chain-iocs.js"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

pass=0
fail=0
check() { # check <名稱> <期望 exit> <實際 exit> [說明]
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
    printf '  ✅ %-34s exit=%s\n' "$1" "$3"
  else
    fail=$((fail + 1))
    printf '  ❌ %-34s 期望=%s 實際=%s  %s\n' "$1" "$2" "$3" "${4:-}"
  fi
}

if [ ! -f "${SCANNER}" ]; then
  echo "❌ 找不到掃描器：${SCANNER}"
  exit 1
fi

MIN_NODE_MAJOR=18
node_major="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null)"
if [ -z "${node_major}" ] || [ "${node_major}" -lt "${MIN_NODE_MAJOR}" ]; then
  echo "❌ [E_NODE_VERSION] 需要 Node.js ${MIN_NODE_MAJOR} 以上，PATH 上的 node 是 $(command -v node || echo '（找不到）') $(node -v 2>/dev/null)"
  echo "   請在當次程序把相容的 Node 排到 PATH 前面，例如：PATH=\"/opt/homebrew/bin:\$PATH\" $0"
  exit 2
fi

# check_old_node <名稱> <掃描器>：把 process.versions.node 改成 12.0.0 後載入掃描器，
# 掃描器檔頭的版本檢查必須 exit 2 並輸出 [E_NODE_VERSION]
check_old_node() {
  node -e '
    Object.defineProperty(process.versions, "node", { value: "12.0.0" });
    require(process.argv[1]);
  ' "$2" >"${TMP_DIR}/old.out" 2>"${TMP_DIR}/old.err"
  local rc=$?
  if [ "${rc}" = 2 ] && grep -q 'E_NODE_VERSION' "${TMP_DIR}/old.err"; then
    pass=$((pass + 1)); printf '  ✅ %-34s exit=%s\n' "$1" "${rc}"
  else
    fail=$((fail + 1))
    printf '  ❌ %-34s 期望=2＋[E_NODE_VERSION] 實際=%s  %s\n' "$1" "${rc}" "$(head -c 160 "${TMP_DIR}/old.err")"
  fi
}

CLEAN_DIR="${TMP_DIR}/clean"
MAL_DIR="${TMP_DIR}/malicious"
NEAR_MISS_DIR="${TMP_DIR}/near-miss"
mkdir -p "${CLEAN_DIR}" "${MAL_DIR}" "${NEAR_MISS_DIR}"

# 乾淨的 package.json
cat > "${CLEAN_DIR}/package.json" <<'EOF'
{
  "name": "probe-clean",
  "version": "1.0.0",
  "dependencies": { "express": "^4.18.0" }
}
EOF

# 含已知惡意套件版本（@cap-js/db-service 2.10.1 為上游 IOC 清單項目）
cat > "${MAL_DIR}/package.json" <<'EOF'
{
  "name": "probe-malicious",
  "version": "1.0.0",
  "dependencies": { "@cap-js/db-service": "2.10.1" }
}
EOF

# 負向案例：套件名在 IOC 清單裡、但版本不是被汙染的版本 → 不應報警
cat > "${NEAR_MISS_DIR}/package.json" <<'EOF'
{
  "name": "probe-near-miss",
  "version": "1.0.0",
  "dependencies": { "@cap-js/db-service": "2.10.2" }
}
EOF

echo "== 掃描器：${SCANNER} =="

node "${SCANNER}" --root "${CLEAN_DIR}" --json >"${TMP_DIR}/clean.json" 2>"${TMP_DIR}/clean.err"
check "clean-dir" 0 $?

node "${SCANNER}" --root "${MAL_DIR}" --json >"${TMP_DIR}/mal.json" 2>"${TMP_DIR}/mal.err"
check "malicious-dir" 1 $?

if grep -q "findings" "${TMP_DIR}/mal.json" && python3 -c "
import json,sys
d=json.load(open('${TMP_DIR}/mal.json'))
sys.exit(0 if d.get('findings') else 1)
" 2>/dev/null; then
  pass=$((pass + 1)); echo "  ✅ malicious-dir JSON 有 findings"
else
  fail=$((fail + 1)); echo "  ❌ malicious-dir JSON 應有 findings：$(head -c 120 "${TMP_DIR}/mal.json")"
fi

node "${SCANNER}" --help >"${TMP_DIR}/help.out" 2>&1
check "help" 0 $?

node "${SCANNER}" --root "${NEAR_MISS_DIR}" --json >"${TMP_DIR}/near.json" 2>"${TMP_DIR}/near.err"
check "near-miss-version" 0 $?

check_old_node "old-node-guard" "${SCANNER}"

# repo 版與全域版是同一份實作的兩個部署位置——行為必須一致
if [ -f "${REPO_SCANNER}" ]; then
  node "${REPO_SCANNER}" --root "${MAL_DIR}" --json >"${TMP_DIR}/repo-mal.json" 2>"${TMP_DIR}/repo-mal.err"
  check "repo-scanner-malicious" 1 $?
  node "${REPO_SCANNER}" --root "${CLEAN_DIR}" --json >"${TMP_DIR}/repo-clean.json" 2>"${TMP_DIR}/repo-clean.err"
  check "repo-scanner-clean" 0 $?
  check_old_node "repo-scanner-old-node-guard" "${REPO_SCANNER}"
else
  echo "  ⚠️  找不到 repo 版掃描器：${REPO_SCANNER}（跳過 repo 版驗證）"
fi

echo
echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
