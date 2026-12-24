"""ui_server - `dispatch-tools.py ui` 的本機 HTTP 伺服器.

模組職責：
  - make_server: 建立只綁 127.0.0.1 的伺服器（帶隨機 token）
  - serve: 印出網址、開瀏覽器、阻塞直到 Ctrl+C

多 repo：伺服器同時掛多份派工單（workspace.yaml 的每個 repo 一份），
每份檔案有自己的寫入鎖，寫 A 不會影響 B。

API（除 GET / 外都要 X-Token 標頭）：
  GET  /?t=<token>   ui.html
  GET  /api/todo     {"repos": [{key, name, path, file, exists, tables}]}
  POST /api/cell     {repo, line, raw, column, value}  → 最新 snapshot
  POST /api/insert   {repo, line, raw, fields}         → 最新 snapshot
  `repo` 省略時：只有一個 repo 就用它；有多個則回 400。
  錯誤：400 驗證失敗、403 token / Host 不符、409 衝突、500 檔案讀寫失敗，
        body 皆為 {"error": "..."}

安全：自訂標頭 X-Token 會觸發 CORS preflight，本伺服器不回應 OPTIONS，
其他網站因此無法跨站寫檔；Host 白名單擋 DNS rebinding。
"""

import json
import secrets
import threading
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, urlsplit

from . import todo_table, workspace

_HTML = Path(__file__).with_name("ui.html")


def _normalize(repos: Any) -> list[dict[str, Any]]:
    """把 {key: path} 或 [{key, name, path, file}] 統一成後者。"""
    if isinstance(repos, dict):
        return [
            {
                "key": key,
                "name": key,
                "path": str(Path(path).parent),
                "file": str(path),
            }
            for key, path in repos.items()
        ]
    return [dict(r) for r in repos]


def make_server(repos: Any, port: int = 0) -> ThreadingHTTPServer:
    """repos 可以是 {key: todo.md 路徑} 或 [{key, name, path, file}]。"""
    token = secrets.token_urlsafe(16)
    repo_list = _normalize(repos)
    locks: dict[str, threading.Lock] = {}
    locks_guard = threading.Lock()

    def lock_for(path: Path) -> threading.Lock:
        """以「解析後的檔案路徑」當 key。

        workspace.yaml 可能有兩個 name 指向同一個檔案（一個用 `~/...`、一個用 symlink 別名），
        這時必須拿到同一把鎖，否則併發寫入會互相覆蓋。
        """
        key = str(path.resolve())
        with locks_guard:
            if key not in locks:
                locks[key] = threading.Lock()
            return locks[key]

    def target_for(key: str) -> Path:
        for repo in repo_list:
            if repo["key"] == key:
                return Path(repo["file"])
        if not key and len(repo_list) == 1:
            return Path(repo_list[0]["file"])
        raise ValueError(f"未知的 repo：{key or '（未指定）'}")

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, fmt, *args):  # 不把每個請求印到終端機
            pass

        def _send(self, status: int, payload, content_type="application/json; charset=utf-8"):
            data = payload if isinstance(payload, bytes) else json.dumps(payload, ensure_ascii=False).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.end_headers()
            self.wfile.write(data)

        def _allowed(self, token_value: str) -> bool:
            port_now = self.server.server_address[1]
            host_ok = self.headers.get("Host") in (f"127.0.0.1:{port_now}", f"localhost:{port_now}")
            return host_ok and secrets.compare_digest(token_value, token)

        def do_GET(self):
            url = urlsplit(self.path)
            if url.path == "/":
                if not self._allowed(parse_qs(url.query).get("t", [""])[0]):
                    return self._send(403, {"error": "token 或 Host 不符"})
                return self._send(200, _HTML.read_bytes(), "text/html; charset=utf-8")
            if url.path == "/api/todo":
                if not self._allowed(self.headers.get("X-Token", "")):
                    return self._send(403, {"error": "token 或 Host 不符"})
                try:
                    return self._send(200, workspace.workspace_snapshot(repo_list))
                except (OSError, UnicodeDecodeError) as e:
                    return self._send(500, {"error": f"讀取派工單失敗：{e}"})
            return self._send(404, {"error": "not found"})

        def do_POST(self):
            if not self._allowed(self.headers.get("X-Token", "")):
                return self._send(403, {"error": "token 或 Host 不符"})
            path = urlsplit(self.path).path
            if path not in ("/api/cell", "/api/insert"):
                return self._send(404, {"error": "not found"})
            target = None
            try:
                body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
                key = str(body.get("repo", "") or "")
                target = target_for(key)
                with lock_for(target):
                    lines = todo_table.load_lines(target)
                    if path == "/api/cell":
                        changed = todo_table.edit_cell(
                            lines, int(body["line"]), body["raw"], body["column"], str(body["value"]))
                    else:
                        todo_table.insert_row(lines, int(body["line"]), body["raw"], dict(body["fields"]))
                        changed = True
                    if changed:
                        todo_table.save_lines(target, lines)
                # 寫入與產生快照是兩件事：快照逐 repo 容錯，其他 repo 讀不到不會讓這裡回 500
                snap = workspace.workspace_snapshot(repo_list)
            except todo_table.ConflictError as e:
                return self._send(409, {"error": str(e)})
            # UnicodeDecodeError 是 ValueError 的子類，必須排在前面
            except (OSError, UnicodeDecodeError) as e:
                return self._send(500, {"error": f"讀寫 {target or '派工單'} 失敗：{e}"})
            except (ValueError, KeyError, TypeError) as e:
                return self._send(400, {"error": str(e)})
            return self._send(200, snap)

    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    server.token = token
    server.repos = repo_list
    return server


def _path_note(repo: dict[str, Any]) -> str:
    return "" if workspace._path_exists(repo["path"]) else "（路徑不存在）"


def serve(repos: Any, port: int = 0, open_browser: bool = True) -> int:
    server = make_server(repos, port)
    url = f"http://127.0.0.1:{server.server_address[1]}/?t={server.token}"
    print(f"派工單編輯介面：{url}", flush=True)
    if len(server.repos) > 1:
        print(f"工作區（{len(server.repos)} 個 repo）：", flush=True)
        for repo in server.repos:
            print(f"  - {repo['name']}：{repo['file']}{_path_note(repo)}", flush=True)
    else:
        print(f"編輯檔案：{server.repos[0]['file']}{_path_note(server.repos[0])}", flush=True)
    print("按 Ctrl+C 結束", flush=True)
    if open_browser:
        webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0
