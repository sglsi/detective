#!/usr/bin/env python3
"""
静态文件服务器 + 后端 API 反向代理。
    - /api/* → 转发到 http://127.0.0.1:3000（可用 BACKEND_URL 覆盖）
    - 其他 → 提供静态文件（web_prototype 目录）
解决沙箱代理不支持 /api/auth/* 路径的问题。
"""
import argparse
import http.server
import socketserver
import os
import re
import urllib.request
import urllib.error

PORT = 8080
BACKEND = os.environ.get("BACKEND_URL", "http://127.0.0.1:3000")

# 外部化知识库目录（/kb/* 静态路由），与 pck 解耦：替换文件并刷新 manifest version 即生效。
PROJECT_DIR = os.path.dirname(os.path.abspath(__file__))
KB_DIR = os.environ.get("KB_DIR") or os.path.join(
    PROJECT_DIR, "godot_project", "data", "knowledge", "kb")

_BUILD_STAMP_RE = re.compile(r"mainPack['\"]?\s*:\s*['\"]index\.pck\?v=([^'\"]+)")


class ProxyHandler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith("/api/"):
            return self._proxy("GET")
        if self.path.startswith("/kb/"):
            return self._serve_kb()
        # 根入口重定向到带构建戳的 index.html：浏览器缓存的旧入口（旧 fileSizes
        # 与新 pck 尺寸不符会导致 loader 校验失败）由此彻底绕开
        if self.path in ("/", "/index.html") or self.path.startswith("/index.html?"):
            from urllib.parse import urlparse, parse_qs
            q = parse_qs(urlparse(self.path).query)
            stamp = self._build_stamp()
            if q.get("v", [""])[0] != stamp:
                self.send_response(302)
                self.send_header("Location", f"/index.html?v={stamp}")
                self.end_headers()
                return
        return super().do_GET()

    def _serve_kb(self):
        """外部化知识库静态路由：/kb/<file> → KB_DIR/<file>。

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
        self.end_headers()
        self.wfile.write(data)

    def _build_stamp(self):
        try:
            with open("index.html", "r", encoding="utf-8") as f:
                m = _BUILD_STAMP_RE.search(f.read(65536))
            if m:
                return m.group(1)
            return str(int(os.path.getmtime("index.html")))
        except OSError:
            return "0"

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
        """将请求转发到后端 http://127.0.0.1:3000"""
        target_url = BACKEND + self.path
        if self.headers.get("Content-Length"):
            body = self.rfile.read(int(self.headers["Content-Length"]))
        else:
            body = None

        req = urllib.request.Request(target_url, data=body, method=method)

        # 透传关键请求头（X-Guest-ID 必须透传：游客身份是云端存档的归属键，
        # 漏掉后端只认令牌 → 游客存档一律 401）
        for hdr in ["Content-Type", "Authorization", "Accept", "X-Guest-ID", "X-Admin-Token",
                    "Access-Control-Request-Method", "Access-Control-Request-Headers"]:
            val = self.headers.get(hdr)
            if val:
                req.add_header(hdr, val)

        # 真实客户端 IP：后端已设 trust proxy=1（只信最近一跳，即本代理），
        # 取 X-Forwarded-For 最后一跳。**覆盖**客户端自带的 XFF —— 否则任何人
        # 伪造一个随机 XFF 就能每次换一个限流桶，200/15min 形同虚设。
        client_ip = self.client_address[0] if self.client_address else "unknown"
        req.add_header("X-Forwarded-For", client_ip)

        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                body = resp.read()
                self.send_response(resp.status)
                # 透传 CORS 和 Content-Type
                for hdr in ["Content-Type", "Access-Control-Allow-Origin",
                            "Access-Control-Allow-Methods", "Access-Control-Allow-Headers",
                            "Access-Control-Allow-Credentials", "Authorization"]:
                    val = resp.headers.get(hdr)
                    if val:
                        self.send_header(hdr, val)
                # 必须显式给 Content-Length：否则响应退化为「连接关闭即结束」的 EOF 定界，
                # 非浏览器客户端（Godot 原生 HTTPClient 等）解析不出 body，报「响应解析失败」。
                self.send_header("Content-Length", str(len(body)))
                # 始终加 CORS 头（兜底）
                self.send_header("Access-Control-Allow-Origin", "*")
                self.end_headers()
                self.wfile.write(body)
        except urllib.error.HTTPError as e:
            body = e.read()
            self.send_response(e.code)
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        except Exception as e:
            body = f'{{"error":"后端代理失败: {e}"}}'.encode()
            self.send_response(502)
            self.send_header("Content-Type", "application/json")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("Access-Control-Allow-Origin", "*")
        super().end_headers()

    def guess_type(self, path):
        ext = os.path.splitext(path)[1].lower()
        return {
            ".html": "text/html; charset=utf-8",
            ".js": "text/javascript",
            ".mjs": "text/javascript",
            ".css": "text/css",
            ".json": "application/json",
            ".png": "image/png",
            ".jpg": "image/jpeg",
            ".jpeg": "image/jpeg",
            ".webp": "image/webp",
            ".ico": "image/x-icon",
            ".svg": "image/svg+xml",
            ".wasm": "application/wasm",
        }.get(ext, super().guess_type(path))

    def log_message(self, fmt, *args):
        pass  # quiet


def main():
    global KB_DIR
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=PORT)
    ap.add_argument("--directory", required=True)
    ap.add_argument("--kb-dir", default=None, help="外部化知识库目录（/kb/* 静态路由）")
    args = ap.parse_args()

    if args.kb_dir:
        KB_DIR = os.path.abspath(args.kb_dir)

    os.chdir(args.directory)
    # 多线程：/api/* 代理是同步阻塞调用，单线程会拖死静态资源请求（导致整站卡死）。
    with http.server.ThreadingHTTPServer(("0.0.0.0", args.port), ProxyHandler) as httpd:
        print(f"[Proxy Server] Serving {args.directory} on 0.0.0.0:{args.port}", flush=True)
        print(f"[Proxy Server] /api/* → {BACKEND}", flush=True)
        print(f"[Proxy Server] /kb/* → {KB_DIR}", flush=True)
        httpd.serve_forever()


if __name__ == "__main__":
    main()
