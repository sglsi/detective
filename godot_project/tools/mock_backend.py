#!/usr/bin/env python3
"""登录二选一验证用的 mock 后端（零生产库写入）。

镜像 backend/src/routes/* 的真实响应形状：
  GET  /api/health            -> {"status":"ok"}
  POST /api/auth/login        -> {"message","token","user"}
  GET  /api/auth/me           -> {"valid":true,...}
  GET  /api/saves             -> {"saves":[...],"count":n}
  GET  /api/saves/slot/<n>    -> {"save":{...}} / 404
  POST /api/saves             -> {"message","save_id","updated_at"}
  POST /api/auth/guest        -> {"guest_id":...}
  GET/POST /api/progress/*    -> {"progress":{}}
控制面（只给探针用）：
  POST /mock/reset            -> 重设云端 + 清空请求日志
  GET  /mock/state            -> {"seq","log","cloud","uploads"}
"""
import datetime
import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STATE = {"cloud": {}, "log": [], "uploads": [], "seq": 0,
         "server_now_ms": 0, "server_writes": 0}
LOCK = threading.Lock()


def _now_ms():
    return int(time.time() * 1000)


def _iso(ms):
    dt = datetime.datetime.fromtimestamp(ms / 1000.0, tz=datetime.timezone.utc)
    return dt.strftime("%Y-%m-%dT%H:%M:%S.") + ("%03dZ" % (ms % 1000))


def _iso_from_ts(ts):
    return _iso(int(ts) * 1000)


def _cloud_updated_at(payload):
    """云端行的服务端时间：优先行内 updated_at，缺失则按 timestamp 合成（老数据兼容）。"""
    return payload.get("updated_at") or _iso_from_ts(int(payload.get("timestamp", 0)))


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    def _send(self, code, obj):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(n) if n else b""
        if not raw:
            return {}
        try:
            return json.loads(raw.decode("utf-8"))
        except Exception:
            return {}

    def _record(self, method, path, body):
        with LOCK:
            STATE["seq"] += 1
            STATE["log"].append({
                "seq": STATE["seq"],
                "t": _now_ms(),
                "method": method,
                "path": path,
                "case_id": body.get("case_id") if isinstance(body, dict) else None,
                "slot": body.get("slot") if isinstance(body, dict) else None,
                "ts": body.get("timestamp") if isinstance(body, dict) else None,
            })

    # ---------- GET ----------
    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/mock/state":
            with LOCK:
                self._send(200, {"seq": STATE["seq"], "log": STATE["log"],
                                 "cloud": STATE["cloud"], "uploads": STATE["uploads"],
                                 "server_now_ms": STATE["server_now_ms"]})
            return
        if path == "/api/health":
            self._record("GET", path, {})
            self._send(200, {"status": "ok"})
            return
        if path == "/api/auth/me":
            self._record("GET", path, {})
            self._send(200, {"valid": True, "user_id": "mock_user_a",
                             "email": "mock@example.com", "is_guest": False})
            return
        if path == "/api/saves":
            self._record("GET", path, {})
            with LOCK:
                saves = []
                for slot, p in sorted(STATE["cloud"].items(), key=lambda kv: int(kv[0])):
                    saves.append({
                        "slot": int(slot),
                        "case_id": p.get("case_id", ""),
                        "scene_id": p.get("scene_id", ""),
                        "timestamp": int(p.get("timestamp", 0)),
                        "save_version": int(p.get("save_version", 1)),
                        "updated_at": _cloud_updated_at(p),
                    })
            self._send(200, {"saves": saves, "count": len(saves)})
            return
        if path.startswith("/api/saves/slot/"):
            self._record("GET", path, {})
            try:
                slot = int(path.rsplit("/", 1)[1])
            except ValueError:
                self._send(400, {"error": "bad slot"})
                return
            with LOCK:
                payload = STATE["cloud"].get(str(slot))
            if payload is None:
                self._send(404, {"error": "该槽位没有存档"})
            else:
                out = dict(payload)
                out["updated_at"] = _cloud_updated_at(payload)
                self._send(200, {"save": out})
            return
        if path.startswith("/api/progress"):
            self._record("GET", path, {})
            self._send(200, {"progress": {}})
            return
        self._record("GET", path, {})
        self._send(404, {"error": "not found"})

    # ---------- POST ----------
    def do_POST(self):
        path = self.path.split("?")[0]
        body = self._body()
        if path == "/mock/reset":
            with LOCK:
                cloud = {}
                for k, v in (body.get("cloud") or {}).items():
                    row = dict(v)
                    row.setdefault("updated_at", _cloud_updated_at(row))
                    cloud[str(k)] = row
                STATE["cloud"] = cloud
                STATE["log"] = []
                STATE["uploads"] = []
                STATE["seq"] = 0
                STATE["server_now_ms"] = int(body.get("server_now_ms") or 0)
                STATE["server_writes"] = 0
            self._send(200, {"ok": True})
            return
        if path == "/api/auth/login":
            self._record("POST", path, body)
            self._send(200, {
                "message": "登录成功",
                "token": "mock-token-a",
                "refresh_token": "mock-refresh",
                "user": {"id": "mock_user_a", "username": "mockA",
                         "email": "mock@example.com", "phone": ""},
            })
            return
        if path == "/api/saves":
            self._record("POST", path, body)
            if not body.get("case_id"):
                self._send(400, {"error": "缺少 case_id"})
                return
            slot = str(int(body.get("slot", 0)))
            with LOCK:
                # 服务端权威时间：真实后端是 new Date().toISOString()，这里同样由服务端生成，
                # server_now_ms 仅用于让探针能确定性地控制服务端时钟。
                if STATE["server_now_ms"]:
                    now_ms = STATE["server_now_ms"] + STATE["server_writes"] * 1000
                    STATE["server_writes"] += 1
                else:
                    now_ms = _now_ms()
                updated_at = _iso(now_ms)
                row = dict(body)
                row["updated_at"] = updated_at
                STATE["cloud"][slot] = row
                STATE["uploads"].append({"slot": int(slot),
                                         "case_id": body.get("case_id"),
                                         "timestamp": body.get("timestamp"),
                                         "updated_at": updated_at})
            self._send(200, {"message": "存档已同步", "save_id": "slot_" + slot,
                             "updated_at": updated_at})
            return
        if path == "/api/auth/guest":
            self._record("POST", path, body)
            self._send(200, {"guest_id": "mock_guest", "expires_at": "2026-12-17T00:00:00Z"})
            return
        if path.startswith("/api/progress"):
            self._record("POST", path, body)
            self._send(200, {"message": "ok"})
            return
        self._record("POST", path, body)
        self._send(404, {"error": "not found"})


if __name__ == "__main__":
    import sys
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 5399
    srv = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print("mock backend on http://127.0.0.1:%d" % port, flush=True)
    srv.serve_forever()
