#!/usr/bin/env python3
"""Static server for the Godot Web build WITH same-origin /api proxy.

Serves the directory given by --directory on --port (default 8081), bound to
0.0.0.0. Critical: .wasm must be served as application/wasm so the browser can
use WebAssembly.instantiateStreaming; Godot's loader otherwise falls back to a
slower ArrayBuffer path. The .pck is fetched as application/octet-stream.

后端反向代理：/api/* → 后端（默认自动探测 3000/3001，勿用 localhost，Windows 下解析到 ::1）
为什么需要它：Godot Web 构建里，浏览器向「绝对地址」http://localhost:3001 发跨域
fetch（尤其是带 JSON body 的 POST）会在运行期失败（沙箱/远程预览下 localhost:3001
不可达，或跨域预检被拦），表现为注册/登录「网络请求失败」。改为同源请求 /api，
由本服务器在服务端转发到后端，彻底消除跨域与可达性问题。

知识库外部化：/kb/* → godot_project/data/knowledge/kb/（manifest.json + KB-*.json）。
知识库因此脱离 pck —— 更新知识库只需替换这些文件（并刷新 manifest 的 version），
玩家下次查阅时按域拉取即可生效，**无需重导出 pck、无需重下 170MB 整包**。
"""
import argparse
import http.server
import socket
import socketserver
import sys
import os
import urllib.request
import urllib.error

PORT = 8081
# 必须用 127.0.0.1 而非 localhost：Windows 上 localhost 优先解析到 IPv6 ::1，
# 而后端 server.js 只监听 IPv4 0.0.0.0，会导致代理转发失败。
# 端口必须与 backend/src/server.js 的 PORT（默认 3000）一致：
# 指向一个没有服务在听的端口会让 Web 端所有 /api 请求 502（表现为注册/登录/存档同步全失败）。
BACKEND = os.environ.get("BACKEND_URL", "http://127.0.0.1:3000")

## 外部化知识库目录（/kb/* 静态路由），由 main() 在 chdir 之前设定。
KB_DIR = ""


def _reachable(url, timeout=0.4):
    """后端可达性探测：只连 TCP，不发 HTTP（避免依赖后端的具体路由）。"""
    try:
        from urllib.parse import urlparse
        parsed = urlparse(url)
        host = parsed.hostname or "127.0.0.1"
        port = parsed.port or 80
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def _pick_backend():
    """选出实际在监听的后端地址。

    端口不能写死：后端 server.js 的 PORT 默认 3000，而部分开发机 3000 被系统服务
    占用、实际跑在 3001。指向一个没人在听的端口会让 Web 端所有 /api 请求 502
    （表现为注册/登录/存档同步全部失败，且看不出原因）。
    """
    candidates = []
    env_url = os.environ.get("BACKEND_URL")
    if env_url:
        candidates.append(env_url)
    candidates += ["http://127.0.0.1:3000", "http://127.0.0.1:3001"]
    for url in candidates:
        if _reachable(url):
            return url
    return candidates[0]


class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith("/api/"):
            return self._proxy("GET")
        if self.path.startswith("/kb/"):
            return self._serve_kb()
        return super().do_GET()

    def _serve_kb(self):
        """外部化知识库静态路由：/kb/<file> → KB_DIR/<file>。

        与 pck 解耦：替换目录内文件并刷新 manifest.json 的 version 即可生效。
        仅允许扁平文件名（manifest.json / KB-X.json），拒绝任何路径穿越。
        """
        rel = self.path.split("?", 1)[0][len("/kb/"):]
        if (not rel) or ("/" in rel) or ("\\" in rel) or (".." in rel):
            self.send_error(404, "Not Found")
            return
        full = os.path.join(KB_DIR, rel)
        if not KB_DIR or not os.path.isfile(full):
            self.send_error(404, "Knowledge base file not found")
            return
        try:
            with open(full, "rb") as f:
                data = f.read()
        except OSError as e:
            self.send_error(500, "Read error: %s" % e)
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        if self.path.startswith("/api/"):
            return self._proxy("POST")
        return super().do_POST()

    def do_PUT(self):
        if self.path.startswith("/api/"):
            return self._proxy("PUT")
        return super().do_PUT()

    def do_DELETE(self):
        if self.path.startswith("/api/"):
            return self._proxy("DELETE")
        return super().do_DELETE()

    def do_OPTIONS(self):
        if self.path.startswith("/api/"):
            return self._proxy("OPTIONS")
        return super().do_OPTIONS()

    def _proxy(self, method):
        target_url = BACKEND + self.path
        length = self.headers.get("Content-Length")
        body = self.rfile.read(int(length)) if length else None

        req = urllib.request.Request(target_url, data=body, method=method)
        # 必须转发 X-Guest-ID：游客身份是云端存档的归属键，
        # 漏掉它后端只认令牌 → 游客存档一律 401（等于 Web 端存档从未上云）。
        for hdr in ["Content-Type", "Authorization", "Accept", "X-Guest-ID",
                    "Access-Control-Request-Method", "Access-Control-Request-Headers"]:
            val = self.headers.get(hdr)
            if val:
                req.add_header(hdr, val)

        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                self.send_response(resp.status)
                for hdr in ["Content-Type", "Access-Control-Allow-Origin",
                            "Access-Control-Allow-Methods", "Access-Control-Allow-Headers",
                            "Access-Control-Allow-Credentials", "Authorization"]:
                    val = resp.headers.get(hdr)
                    if val:
                        self.send_header(hdr, val)
                self.send_header("Access-Control-Allow-Origin", "*")
                self.end_headers()
                self.wfile.write(resp.read())
        except urllib.error.HTTPError as e:
            self.send_response(e.code)
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(e.read())
        except Exception as e:
            self.send_response(502)
            self.send_header("Content-Type", "application/json")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(f'{{"error":"后端代理失败: {e}"}}'.encode())

    def end_headers(self):
        # Disable caching during development so rebuilds show immediately.
        self.send_header("Cache-Control", "no-store")
        # NOTE: 本游戏 GODOT_THREADS_ENABLED=false（单线程 wasm，不需要跨域隔离）。
        # 因此不设置 COOP/COEP，否则 require-corp 会阻止游戏页面向本机后端
        # (localhost:3001) 发起跨域 HTTPRequest（后端仅返回
        # Cross-Origin-Resource-Policy: same-origin，COEP 下会被拦截）。
        super().end_headers()

    def guess_type(self, path):
        ext = os.path.splitext(path)[1].lower()
        return {
            ".wasm": "application/wasm",
            ".js": "text/javascript",
            ".mjs": "text/javascript",
            ".pck": "application/octet-stream",
            ".html": "text/html; charset=utf-8",
            ".png": "image/png",
            ".ico": "image/x-icon",
            ".json": "application/json",
            ".css": "text/css",
        }.get(ext, super().guess_type(path))

    def log_message(self, fmt, *args):
        pass  # quiet


def main():
    global KB_DIR, BACKEND
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=PORT)
    ap.add_argument("--directory", required=True)
    ap.add_argument("--kb-dir", default="",
                    help="外部化知识库目录（/kb/* 静态路由），"
                         "默认 godot_project/data/knowledge/kb")
    ap.add_argument("--backend", default="",
                    help="后端基地址（默认自动探测 3000/3001）")
    args = ap.parse_args()

    if args.backend:
        BACKEND = args.backend
    else:
        BACKEND = _pick_backend()

    # 必须在 chdir 之前解析为绝对路径（chdir 后相对路径会指向 web_build）。
    repo_root = os.path.dirname(os.path.abspath(__file__))
    KB_DIR = args.kb_dir or os.path.join(repo_root, "godot_project", "data", "knowledge", "kb")

    os.chdir(args.directory)

    # Windows 陷阱：SO_REUSEADDR 允许多个进程同时 bind 同一端口，反复启动会
    # 叠加出 N 个实例，浏览器请求随机命中旧实例 → 拿到旧构建/旧行为，极难排查。
    # 用 SO_EXCLUSIVEADDRUSE 独占绑定：端口被占时直接报错退出，而不是静默叠加。
    class ExclusiveHTTPServer(http.server.ThreadingHTTPServer):
        allow_reuse_address = False

        def server_bind(self):
            if sys.platform == "win32":
                self.socket.setsockopt(
                    socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
            super().server_bind()

    # 多线程：/api/* 代理是同步阻塞调用，单线程会拖死静态资源请求（导致整站卡死）。
    try:
        httpd = ExclusiveHTTPServer(("0.0.0.0", args.port), Handler)
    except OSError as e:
        print(f"[FATAL] 端口 {args.port} 已被占用（{e}）。"
              f"请先停掉旧实例：netstat -ano | findstr :{args.port}", flush=True)
        sys.exit(1)
    with httpd:
        print(f"Serving {args.directory} on http://0.0.0.0:{args.port}  (/api/* → {BACKEND})", flush=True)
        print(f"Knowledge base: /kb/* → {KB_DIR}", flush=True)
        httpd.serve_forever()


if __name__ == "__main__":
    main()
