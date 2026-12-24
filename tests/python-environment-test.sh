#!/usr/bin/env bash
# T-022／T-024：Python 開發環境契約測試，僅操作測試建立的暫存目錄。
# T-024：負向案例一律比對腳本的專屬錯誤代碼（[E_*]），並斷言沒有出現成功訊息，
# 避免寬鬆字串讓「因別的原因失敗」也被算成通過。
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SANDBOX="$(mktemp -d)" || exit 1
trap 'rm -rf -- "$SANDBOX"' EXIT
FIXTURE="$SANDBOX/repo"
TEST_HOME="$SANDBOX/home"
mkdir -p "$FIXTURE/scripts" "$TEST_HOME" || exit 1
cp "$REPO_ROOT/scripts/verify-environment.sh" "$FIXTURE/scripts/" || exit 1

pass=0
fail=0
ok() { echo "  PASS: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }

STRICT_OK='ok: Python 3.11 與鎖定依賴一致'

run_verify() {
    HOME="$TEST_HOME" bash "$FIXTURE/scripts/verify-environment.sh" "$@"
}

echo '== PE-1：一般模式相容性 =='
out="$(run_verify 2>&1)"; rc=$?
if [ "$rc" -eq 0 ]; then
    ok '一般模式不因缺少專案環境而失敗'
else
    bad "一般模式 exit=$rc"; echo "$out"
fi
if ! printf '%s\n' "$out" | grep -Fq 'Python 專案環境（嚴格模式）'; then
    ok '一般模式不執行嚴格檢查'
else
    bad '一般模式意外執行嚴格檢查'
fi

echo '== PE-2：嚴格模式拒絕缺少環境 =='
out="$(run_verify --strict-python 2>&1)"; rc=$?
if [ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -Fq '[E_VENV_MISSING]'; then
    ok '缺少 .venv 時 exit 1 並回報 E_VENV_MISSING'
else
    bad "缺少 .venv 未被正確拒絕，exit=$rc"; echo "$out"
fi

echo '== PE-3：參數錯誤 =='
out="$(run_verify --strict-pythno 2>&1)"; rc=$?
if [ "$rc" -eq 2 ] && printf '%s\n' "$out" | grep -Fq '未知參數 --strict-pythno'; then
    ok '未知參數 exit 2 並回報'
else
    bad "未知參數處理不符，exit=$rc"; echo "$out"
fi
out="$(run_verify --strict-python extra 2>&1)"; rc=$?
if [ "$rc" -eq 2 ] && printf '%s\n' "$out" | grep -Fq '用法'; then
    ok '多餘參數 exit 2 並顯示用法'
else
    bad "多餘參數處理不符，exit=$rc"; echo "$out"
fi

echo '== PE-4：建立隔離測試環境 =='
cp "$REPO_ROOT/pyproject.toml" "$REPO_ROOT/uv.lock" "$FIXTURE/" || exit 1
SOURCE_PYTHON="$REPO_ROOT/.venv/bin/python"
if [ ! -x "$SOURCE_PYTHON" ] || ! command -v uv >/dev/null 2>&1; then
    echo 'ERROR: 請先依 lockfile 建立專案環境，測試不可跳過依賴驗證'
    exit 1
fi
CACHE_DIR="$(uv cache dir)" || exit 1
export UV_CACHE_DIR="$CACHE_DIR"
fixture_sync() {
    env -u VIRTUAL_ENV -u UV_PROJECT -u UV_WORKING_DIRECTORY UV_PROJECT_ENVIRONMENT="$FIXTURE/.venv" uv sync --project "$FIXTURE" --python "$SOURCE_PYTHON" --locked --offline --no-python-downloads --no-build --link-mode copy
}
# 期望嚴格模式 exit 1、輸出含指定錯誤代碼、且不含成功訊息。
expect_failure() {
    local label="$1" code="$2" output status
    output="$(run_verify --strict-python 2>&1)"; status=$?
    if [ "$status" -eq 1 ] && printf '%s\n' "$output" | grep -Fq "[$code]" && ! printf '%s\n' "$output" | grep -Fq "$STRICT_OK"; then
        ok "${label}（${code}）"
    else
        bad "${label}：期望 ${code}，exit=${status}"; echo "$output"
    fi
}
expect_success() {
    local label="$1" output status
    output="$(run_verify --strict-python 2>&1)"; status=$?
    if [ "$status" -eq 0 ] && printf '%s\n' "$output" | grep -Fq "$STRICT_OK"; then
        ok "$label"
    else
        bad "${label}，exit=${status}"; echo "$output"; return 1
    fi
}
# 由 fixture 的專案 Python 取得 site-packages 路徑，不硬編碼 Python 版本。
fixture_site() {
    "$FIXTURE/.venv/bin/python" -I -B -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])'
}

# 使用真正的其他版本 Python，僅在臨時 fixture 建立虛擬環境。
WRONG_PYTHON=''
for candidate in /usr/bin/python3 "$(command -v python3 || true)"; do
    if [ -x "$candidate" ] && "$candidate" -I -B -c 'import sys; sys.exit(0 if sys.version_info[:2] != (3, 11) else 1)' 2>/dev/null; then
        WRONG_PYTHON="$candidate"
        break
    fi
done
if [ -n "$WRONG_PYTHON" ]; then
    "$WRONG_PYTHON" -m venv --without-pip "$FIXTURE/.venv" || exit 1
    expect_failure '錯誤 Python 版本被拒絕' 'E_PY_VERSION'
    rm -rf -- "$FIXTURE/.venv"
else
    bad '未取得其他版本 Python，無法完成真實版本負向測試'
fi

uv venv --python "$SOURCE_PYTHON" --offline --no-python-downloads "$FIXTURE/.venv" || exit 1
expect_failure '空虛擬環境被拒絕' 'E_UV_CHECK'
fixture_sync || exit 1

# 使用隔離解譯器建立內容快照，驗證嚴格檢查不改寫專案環境。
snapshot() {
    "$SOURCE_PYTHON" -I -B -c 'import hashlib,sys; from pathlib import Path; root=Path(sys.argv[1]); paths=[root/"pyproject.toml",root/"uv.lock",*sorted((root/".venv").rglob("*"))]; print("\n".join(str(p.relative_to(root))+":"+("link:"+str(p.readlink()) if p.is_symlink() else hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else "dir") for p in paths))' "$FIXTURE"
}
before="$(snapshot)" || exit 1
expect_success '完整鎖版環境通過嚴格檢查'
after="$(snapshot)" || exit 1
if [ "$before" = "$after" ]; then
    ok '嚴格檢查前後環境、設定及 lockfile 內容一致'
else
    bad '嚴格檢查改動了環境或鎖版檔'
fi
SITE="$(fixture_site)" || exit 1

echo '== PE-5：跨專案呼叫與 cwd 隔離 =='
# 呼叫端專案放入會蓋過標準庫／PyYAML 的同名模組；若嚴格模式把 cwd 放進 sys.path 就會被執行。
FOREIGN="$SANDBOX/foreign"
mkdir -p "$FOREIGN" || exit 1
printf '[project]\nname = "foreign"\nversion = "1.0"\nrequires-python = ">=3.11"\n' > "$FOREIGN/pyproject.toml"
printf 'import sys\nsys.stderr.write("SHADOW-MODULE-EXECUTED\\n")\nsys.exit(97)\n' > "$FOREIGN/yaml.py"
cp "$FOREIGN/yaml.py" "$FOREIGN/json.py"
# 嚴格模式的 workspace 檢查（spec「完整鎖版環境」情境）：放入 dispatch-tools 與 workspace.yaml。
mkdir -p "$FIXTURE/skills/dispatch-task-execution" "$TEST_HOME/.claude" || exit 1
cp -R "$REPO_ROOT/skills/dispatch-task-execution/scripts" "$FIXTURE/skills/dispatch-task-execution/" || exit 1
printf 'repos:\n  - name: t024-fixture\n    path: %s\n' "$FIXTURE" > "$TEST_HOME/.claude/workspace.yaml"
# 假 python3 放在 PATH 最前面：嚴格模式若退回系統 python3，workspace 檢查就會失敗。
mkdir -p "$SANDBOX/fakebin" || exit 1
printf '#!/bin/sh\necho FAKE-SYSTEM-PYTHON >&2\nexit 98\n' > "$SANDBOX/fakebin/python3"
chmod +x "$SANDBOX/fakebin/python3"
out="$(cd "$FOREIGN" && PATH="$SANDBOX/fakebin:$PATH" VIRTUAL_ENV="$FOREIGN/.venv" UV_PROJECT="$FOREIGN" UV_PROJECT_ENVIRONMENT="$FOREIGN/.venv" run_verify --strict-python 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && [ ! -e "$FOREIGN/.venv" ] && printf '%s\n' "$out" | grep -Fq "$STRICT_OK"; then
    ok '其他專案 cwd、已啟用 venv 與 uv 環境變數不影響本 repo'
else
    bad "跨專案檢查失敗，exit=$rc"; echo "$out"
fi
if ! printf '%s\n' "$out" | grep -Fq 'SHADOW-MODULE-EXECUTED'; then
    ok '呼叫端 cwd 的同名模組（yaml.py／json.py）未被載入'
else
    bad '嚴格模式載入了呼叫端 cwd 的同名模組'
fi
if printf '%s\n' "$out" | grep -Fq 'ok: PyYAML 已安裝' && printf '%s\n' "$out" | grep -Eq '(ok|warn): t024-fixture'; then
    ok '嚴格模式的 workspace 檢查使用專案解譯器完成'
else
    bad '嚴格模式的 workspace 檢查未完成'; echo "$out"
fi
rm -rf -- "$TEST_HOME/.claude"

echo '== PE-6：依賴漂移 =='
mv "$FIXTURE/uv.lock" "$FIXTURE/uv.lock.saved" || exit 1
expect_failure '缺少 lockfile 被拒絕' 'E_LOCK_MISSING'
if [ ! -e "$FIXTURE/uv.lock" ]; then
    ok '驗證不會自動重建 lockfile'
else
    bad '驗證意外重建 lockfile'
fi
mv "$FIXTURE/uv.lock.saved" "$FIXTURE/uv.lock" || exit 1
# 以 uv 實際安裝與 lockfile 不同的直接依賴版本，製造真實的已安裝版本漂移。
env -u VIRTUAL_ENV uv pip install --python "$FIXTURE/.venv/bin/python" --offline --no-deps --link-mode copy 'PyYAML==6.0.2' >/dev/null 2>&1
drift_rc=$?
if [ "$drift_rc" -eq 0 ]; then
    expect_failure '直接依賴版本漂移被拒絕' 'E_UV_CHECK'
else
    # 離線快取沒有 6.0.2 時改寫 metadata（同時更新 RECORD 內的 dist-info 名稱，避免變成「安裝損壞」）。
    "$SOURCE_PYTHON" -I -B -c '
import re, sys
from pathlib import Path
site = Path(sys.argv[1])
p = next(site.glob("pyyaml-*.dist-info"), None) or next(site.glob("PyYAML-*.dist-info"))
old = p.name
new = re.sub(r"-[^-]+\.dist-info$", "-0.0.1.dist-info", old)
m = p / "METADATA"
m.write_text(re.sub(r"(?m)^Version: .+$", "Version: 0.0.1", m.read_text(), count=1))
r = p / "RECORD"
r.write_text(r.read_text().replace(old + "/", new + "/"))
p.rename(p.with_name(new))
' "$SITE" || exit 1
    expect_failure '直接依賴版本漂移被拒絕（metadata 模擬）' 'E_UV_CHECK'
fi
mv "$FIXTURE/.venv" "$SANDBOX/drifted-venv" || exit 1
fixture_sync || exit 1
expect_success '版本漂移測試後重建乾淨環境' || exit 1

echo '== PE-7：額外套件、依賴宣告漂移與無法載入 =='
EXTRA_DIST="$SITE/t022_extra-1.0.dist-info"
mkdir -p "$EXTRA_DIST" || exit 1
printf 'Metadata-Version: 2.1\nName: t022-extra\nVersion: 1.0\n' > "$EXTRA_DIST/METADATA"
printf 't022_extra-1.0.dist-info/METADATA,,\nt022_extra-1.0.dist-info/RECORD,,\n' > "$EXTRA_DIST/RECORD"
expect_failure '未鎖定的額外套件被拒絕' 'E_UV_CHECK'
rm -rf -- "$EXTRA_DIST"
expect_success '移除額外套件後恢復乾淨環境' || exit 1
cp "$FIXTURE/pyproject.toml" "$FIXTURE/pyproject.toml.saved" || exit 1
"$SOURCE_PYTHON" -I -B -c 'import sys; from pathlib import Path; p=Path(sys.argv[1]); text=p.read_text(); assert "PyYAML==6.0.3" in text; p.write_text(text.replace("PyYAML==6.0.3", "PyYAML==6.0.2"))' "$FIXTURE/pyproject.toml" || exit 1
before="$(snapshot)" || exit 1
expect_failure '依賴宣告與 lockfile 不一致時被拒絕' 'E_UV_CHECK'
after="$(snapshot)" || exit 1
if [ "$before" = "$after" ]; then
    ok '依賴宣告漂移時仍保持唯讀'
else
    bad '依賴宣告漂移時修改了環境或 lockfile'
fi
mv "$FIXTURE/pyproject.toml.saved" "$FIXTURE/pyproject.toml" || exit 1
# uv --check 不驗證檔案內容；套件被破壞時須由 import 檢查攔下。
YAML_INIT="$SITE/yaml/__init__.py"
cp "$YAML_INIT" "$SANDBOX/yaml_init.saved" || exit 1
printf '\nraise ImportError("t024 corrupted")\n' >> "$YAML_INIT"
expect_failure '套件內容損壞時 import 檢查攔下' 'E_IMPORT'
cp "$SANDBOX/yaml_init.saved" "$YAML_INIT" || exit 1
expect_success '修復套件後恢復通過' || exit 1

echo '== PE-8：禁止繼承全域套件 =='
cp "$FIXTURE/.venv/pyvenv.cfg" "$SANDBOX/pyvenv.cfg.saved" || exit 1
"$SOURCE_PYTHON" -I -B -c 'import re,sys; from pathlib import Path; p=Path(sys.argv[1]); text,n=re.subn(r"(?im)^include-system-site-packages\s*=\s*false\s*$", "include-system-site-packages = true", p.read_text()); assert n==1; p.write_text(text+"\n")' "$FIXTURE/.venv/pyvenv.cfg" || exit 1
expect_failure '繼承全域 site-packages 被拒絕' 'E_SITE_PACKAGES'
cp "$SANDBOX/pyvenv.cfg.saved" "$FIXTURE/.venv/pyvenv.cfg" || exit 1
# pyvenv.cfg 重複 key 時 CPython 以最後一列為準；保留原本的 false 列再追加 true。
printf 'include-system-site-packages = true\n' >> "$FIXTURE/.venv/pyvenv.cfg"
expect_failure '重複 key 以最後一列 true 為準時被拒絕' 'E_SITE_PACKAGES'
cp "$SANDBOX/pyvenv.cfg.saved" "$FIXTURE/.venv/pyvenv.cfg" || exit 1
expect_success '恢復鎖版環境後嚴格檢查重新通過'

echo "== 結果：通過 $pass / 失敗 $fail =="
[ "$fail" -eq 0 ]
