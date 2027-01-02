#!/usr/bin/env python3
"""登录二选一验证用的 mock 后端（零生产库写入）。

镜像 backend/src/routes/* 的真实响应形状：
  GET  /api/health            -> {"status":"ok"}
  POST /api/auth/login        -> {"message","token","user"}
  GET  /api/auth/me           -> {"valid":true,...}
  GET  /api/saves             -> {"saves":[...],"count":n}
  GET  /api/saves/slot/<n>    -> {"save":{...}} / 404
  POST /api/saves             -> {"message","save_id","updated_at"}
  DELETE /api/saves/slot/<n>  -> {"message","slot","deleted":true} / 404 / 401
  POST /api/auth/guest        -> {"guest_id":...}
  POST /api/auth/register     -> {"message","token","refresh_token","user"}
  POST /api/auth/refresh      -> 令牌续期（mode=ok 200 新令牌 / reject 401 / 501 501）
  GET/POST /api/progress/*    -> {"progress":{}}
控制面（只给探针用）：
  POST /mock/reset            -> 重设云端 + 清空请求日志/上传/删除记录 + 故障队列 + auth 状态
  POST /mock/fault            -> {"upload":[500,500],"delete":[500]} 依次返回这些状态码
  POST /mock/auth             -> 设置令牌续期场景（expired_tokens/refresh_mode/new_token/...）
  GET  /mock/state            -> {"seq","log","cloud","cloud_b","uploads","deletes","fault","auth"}

云空间：默认所有请求都落到 mock_user_a 的 cloud（兼容既有探针的 st["cloud"]）；
`Authorization: Bearer mock-token-b` 走 mock_user_b 的独立 cloud_b，用于越权用例。
DELETE 额外按完整身份判定：Bearer → 对应用户；只有 X-Guest-ID → guest:<id>；都没有 → 401。
"""
import datetime
import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

def _default_auth():
    """令牌续期场景（默认：无过期令牌、refresh 正常放行）。"""
    return {
        "expired_tokens": [],      # 带这些 Bearer 的请求一律 401（模拟 access_token 过期）
        "refresh_mode": "ok",      # ok / reject / 501
        "new_token": "mock-token-refreshed",
        "new_refresh": "mock-refresh-2",
        "delay_ms": 0,             # refresh 响应延迟，用于并发场景
        "refresh_calls": 0,        # 收到多少次 /api/auth/refresh
    }


STATE = {"cloud": {}, "cloud_b": {}, "guests": {}, "log": [], "uploads": [], "deletes": [],
         "fault": {}, "seq": 0, "server_now_ms": 0, "server_writes": 0,
         "auth": _default_auth()}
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


def _fault_code(kind):
    """按序取出一个注入的故障状态码（无则 0 = 正常处理）。"""
    with LOCK:
        q = STATE["fault"].get(kind) or []
        if q:
            return int(q.pop(0))
    return 0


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

    def _bearer(self):
        auth = self.headers.get("Authorization") or ""
        if auth.startswith("Bearer "):
            return auth[len("Bearer "):].strip()
        return ""

    def _cloud_key(self):
        """GET/POST 用：只有明确带 mock-token-b 才切到 B 空间（其余保持 A，兼容既有探针）。"""
        return "cloud_b" if self._bearer() == "mock-token-b" else "cloud"

    def _token_rejected(self):
        """Bearer 在 expired_tokens 里 → 该请求按「access_token 已过期」返回 401。"""
        tok = self._bearer()
        if not tok:
            return False
        with LOCK:
            return tok in (STATE["auth"].get("expired_tokens") or [])

    def _auth_user(self):
        """DELETE 用：按完整身份判定归属，无任何身份返回 None（→ 401）。"""
        tok = self._bearer()
        if tok:
            return "mock_user_b" if tok == "mock-token-b" else "mock_user_a"
        gid = (self.headers.get("X-Guest-ID") or "").strip()
        if gid:
            return "guest:" + gid
        return None

    # ---------- GET ----------
    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/mock/state":
            with LOCK:
                self._send(200, {"seq": STATE["seq"], "log": STATE["log"],
                                 "cloud": STATE["cloud"], "cloud_b": STATE["cloud_b"],
                                 "uploads": STATE["uploads"], "deletes": STATE["deletes"],
                                 "fault": STATE["fault"], "auth": STATE["auth"],
                                 "server_now_ms": STATE["server_now_ms"]})
            return
        if path == "/api/health":
            self._record("GET", path, {})
            self._send(200, {"status": "ok"})
            return
        if path == "/api/auth/me":
            self._record("GET", path, {})
            if self._token_rejected():
                self._send(200, {"valid": False, "reason": "invalid_token"})
                return
            self._send(200, {"valid": True, "user_id": "mock_user_a",
                             "email": "mock@example.com", "is_guest": False})
            return
        if path == "/api/saves":
            self._record("GET", path, {})
            if self._token_rejected():
                self._send(401, {"error": "认证令牌无效或已过期"})
                return
            key = self._cloud_key()
            with LOCK:
                saves = []
                for slot, p in sorted(STATE[key].items(), key=lambda kv: int(kv[0])):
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
            key = self._cloud_key()
            with LOCK:
                payload = STATE[key].get(str(slot))
            if payload is None:
                self._send(404, {"error": "该槽位没有存档"})
            else:
                # 与真实后端 storage.js 同形状：payload 原样平铺 + 服务端信封 `_meta`
                # （信封混进 payload 顶层会让客户端 checksum 必错）
                out = dict(payload)
                out["_meta"] = {
                    "id": "mock-%s-%s" % (key, slot),
                    "user_id": key,
                    "case_id": payload.get("case_id", ""),
                    "slot": slot,
                    "timestamp": int(payload.get("timestamp", 0)),
                    "created_at": _cloud_updated_at(payload),
                    "updated_at": _cloud_updated_at(payload),
                }
                self._send(200, {"save": out})
            return
        if path.startswith("/api/progress"):
            self._record("GET", path, {})
            if self._token_rejected():
                self._send(401, {"error": "认证令牌无效或已过期"})
                return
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
                cloud_b = {}
                for k, v in (body.get("cloud_b") or {}).items():
                    row = dict(v)
                    row.setdefault("updated_at", _cloud_updated_at(row))
                    cloud_b[str(k)] = row
                STATE["cloud"] = cloud
                STATE["cloud_b"] = cloud_b
                STATE["guests"] = {}
                STATE["log"] = []
                STATE["uploads"] = []
                STATE["deletes"] = []
                STATE["fault"] = {k: list(v) for k, v in (body.get("fault") or {}).items()}
                STATE["seq"] = 0
                STATE["server_now_ms"] = int(body.get("server_now_ms") or 0)
                STATE["server_writes"] = 0
                auth = _default_auth()
                for k, v in (body.get("auth") or {}).items():
                    auth[k] = v
                STATE["auth"] = auth
            self._send(200, {"ok": True})
            return
        if path == "/mock/fault":
            with LOCK:
                for kind in ("upload", "delete"):
                    if kind in body:
                        STATE["fault"][kind] = [int(c) for c in (body.get(kind) or [])]
            self._send(200, {"ok": True, "fault": STATE["fault"]})
            return
        if path == "/mock/auth":
            with LOCK:
                for k in ("expired_tokens", "refresh_mode", "new_token", "new_refresh", "delay_ms"):
                    if k in body:
                        STATE["auth"][k] = body[k]
                if body.get("reset_calls"):
                    STATE["auth"]["refresh_calls"] = 0
                cur = dict(STATE["auth"])
            self._send(200, {"ok": True, "auth": cur})
            return
        if path == "/api/auth/refresh":
            self._record("POST", path, body)
            with LOCK:
                STATE["auth"]["refresh_calls"] += 1
                mode = STATE["auth"].get("refresh_mode", "ok")
                delay = int(STATE["auth"].get("delay_ms", 0) or 0)
                new_tok = STATE["auth"]["new_token"]
                new_rt = STATE["auth"]["new_refresh"]
            if delay > 0:
                time.sleep(delay / 1000.0)
            if mode == "501":
                self._send(501, {"error": "当前存储模式不支持令牌续期，请重新登录"})
                return
            if mode == "reject" or not body.get("refresh_token"):
                self._send(401, {"error": "登录凭证已失效，请重新登录"})
                return
            self._send(200, {
                "message": "令牌已刷新",
                "token": new_tok,
                "refresh_token": new_rt,
                "expires_at": int(time.time()) + 3600,
                "expires_in": 3600,
                "user": {"id": "mock_user_a", "email": "mock@example.com"},
            })
            return
        if path == "/api/auth/register":
            self._record("POST", path, body)
            self._send(201, {
                "message": "注册成功",
                "token": "mock-token-a",
                "refresh_token": "mock-refresh-reg",
                "user": {"id": "mock_user_a", "username": body.get("username") or "mockA",
                         "email": body.get("email") or "mock@example.com"},
            })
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
            if self._token_rejected():
                self._send(401, {"error": "认证令牌无效或已过期"})
                return
            if not body.get("case_id"):
                self._send(400, {"error": "缺少 case_id"})
                return
            code = _fault_code("upload")
            if code:
                self._send(code, {"error": "模拟上传故障 %d" % code})
                return
            slot = str(int(body.get("slot", 0)))
            key = self._cloud_key()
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
                STATE[key][slot] = row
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
        self._record("POST", path, {})
        self._send(404, {"error": "not found"})

    # ---------- PUT ----------
    def do_PUT(self):
        path = self.path.split("?")[0]
        body = self._body()
        if path.startswith("/api/progress"):
            self._record("PUT", path, body)
            if self._token_rejected():
                self._send(401, {"error": "认证令牌无效或已过期"})
                return
            self._send(200, {"message": "ok"})
            return
        self._record("PUT", path, body)
        self._send(404, {"error": "not found"})

    # ---------- DELETE ----------
    def do_DELETE(self):
        path = self.path.split("?")[0]
        if path.startswith("/api/saves/slot/"):
            self._record("DELETE", path, {})
            user = self._auth_user()
            if user is None:
                self._send(401, {"error": "未提供认证令牌"})
                return
            try:
                slot = int(path.rsplit("/", 1)[1])
            except ValueError:
                self._send(400, {"error": "bad slot"})
                return
            code = _fault_code("delete")
            if code:
                self._send(code, {"error": "模拟删除故障 %d" % code})
                return
            with LOCK:
                if user == "mock_user_b":
                    space = STATE["cloud_b"]
                elif user.startswith("guest:"):
                    space = STATE["guests"].setdefault(user, {})
                else:
                    space = STATE["cloud"]
                existed = str(slot) in space
                space.pop(str(slot), None)
                STATE["deletes"].append({"user": user, "slot": slot, "existed": existed})
            if not existed:
                self._send(404, {"error": "该槽位没有存档"})
                return
            self._send(200, {"message": "存档已删除", "slot": slot, "deleted": True})
            return
        self._record("DELETE", path, {})
        self._send(404, {"error": "not found"})


if __name__ == "__main__":
    import sys
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 5399
    srv = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print("mock backend on http://127.0.0.1:%d" % port, flush=True)
    srv.serve_forever()
