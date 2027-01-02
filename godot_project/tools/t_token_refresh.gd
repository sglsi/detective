extends SceneTree

## 回归：token 续期（后端 /api/auth/refresh 转发 + 401 单飞刷新重试一次 + 场景内过期提示）
## 全程指向 mock_backend.py，不触真实后端、不写真实库。
##
## 用法：
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project --script res://tools/t_token_refresh.gd
##
## 覆盖：
##   T1 登录保存 refresh_token（内存 + session.json）
##   T2 401 → 刷新成功 → 原请求重试一次成功，token / session.json 已更新
##   T3 刷新后仍 401 → 只重试一次，不死循环
##   T4 刷新被拒（401）→ 降级游客、内存进度保留、场景内提示「登录已过期」
##   T5 local 模式 501 → 视为不可刷新，走降级路径、不重试
##   T6 并发 5 个 401 只发出 1 次 refresh
##   T7 register 响应带 refresh_token 且被保存
##   T8 旧 session.json（无 refresh_token 字段）读取不报错，且 401 直接降级
##   T9 降级后离线队列不身份错位（游客身份不重放登录用户的 upload_save）

const DEFAULT_MOCK := "http://127.0.0.1:5399"
const GUARD_PATHS := ["user://session.json", "user://pending_requests.json",
	"user://guest_identity.json", "user://pending_slot_deletes.json"]

var mock := ""
var _pass := 0
var _fail := 0
var _file_backups: Dictionary = {}
var _conc_results: Array = []
var _conc_done := 0

func _initialize() -> void:
	call_deferred("_run")

# ---------- 基础设施 ----------

func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("[PASS] ", label, ("  " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("[FAIL] ", label, ("  " + detail) if detail != "" else "")

func _http(method: int, url: String, body: Dictionary = {}) -> Dictionary:
	var http := HTTPRequest.new()
	root.add_child(http)
	http.timeout = 10.0
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	var payload := JSON.stringify(body) if not body.is_empty() else ""
	var err := http.request(url, headers, method, payload)
	if err != OK:
		http.queue_free()
		return {"error": true, "message": "request err " + str(err)}
	var r = await http.request_completed
	http.queue_free()
	var code := int(r[1])
	var text: String = (r[3] as PackedByteArray).get_string_from_utf8()
	var parsed = JSON.parse_string(text)
	return {"code": code, "data": parsed if parsed is Dictionary else {}}

func _mock_post(path: String, body: Dictionary) -> Dictionary:
	return await _http(HTTPClient.METHOD_POST, mock + path, body)

func _mock_state() -> Dictionary:
	var r = await _http(HTTPClient.METHOD_GET, mock + "/mock/state")
	return r.get("data", {})

func _log_paths(st: Dictionary) -> Array:
	var out: Array = []
	var log: Array = st.get("log", [])
	for e in log:
		if e is Dictionary:
			out.append(str(e.get("method", "")) + " " + str(e.get("path", "")))
	return out

func _count_log(st: Dictionary, entry: String) -> int:
	var n := 0
	for p in _log_paths(st):
		if str(p) == entry:
			n += 1
	return n

func _refresh_calls(st: Dictionary) -> int:
	var a = st.get("auth", {})
	if a is Dictionary:
		return int(a.get("refresh_calls", 0))
	return -1

func _backup_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		_file_backups[path] = {"exists": false}
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_file_backups[path] = {"exists": false}
		return
	_file_backups[path] = {"exists": true, "text": f.get_as_text()}
	f.close()

func _restore_files() -> void:
	for path in _file_backups.keys():
		var b: Dictionary = _file_backups[path]
		if bool(b.get("exists", false)):
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string(str(b.get("text", "")))
				f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	return d if d is Dictionary else {}

func _write_json(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()

func _wait_until(cond: Callable, timeout: float = 10.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await create_timer(0.05).timeout
	return bool(cond.call())

# ---------- 主流程 ----------

func _login(api, auth) -> void:
	await _mock_post("/mock/auth", {
		"expired_tokens": [], "refresh_mode": "ok",
		"new_token": "mock-token-refreshed", "new_refresh": "mock-refresh-2",
		"delay_ms": 0, "reset_calls": true,
	})
	api.is_online = true
	await auth.login("mock@example.com", "pw")
	api.is_online = true

func _conc_task(idx: int) -> void:
	var r = await root.get_node("APIManager").get_save_list()
	_conc_results.append(r)
	_conc_done += 1

func _run() -> void:
	await process_frame
	mock = OS.get_environment("MOCK_URL")
	if mock == "":
		mock = DEFAULT_MOCK

	var api = root.get_node_or_null("APIManager")
	var auth = root.get_node_or_null("AuthManager")
	var gm = root.get_node_or_null("GameManager")
	var notif = root.get_node_or_null("NotificationSystem")
	if api == null or auth == null or gm == null or notif == null:
		print("[FATAL] autoload 缺失")
		quit(1)
		return

	# 防呆：全程只打 mock；清空身份与队列，避免任何真实后端/真实库写入
	api.base_url = mock
	api.is_online = false
	api.auth_token = ""
	api.refresh_token = ""
	api.guest_id = ""
	api.pending_requests.clear()
	api.set_probe_interval(3600.0)
	for p in GUARD_PATHS:
		_backup_file(p)

	var probe_state = await _mock_state()
	if probe_state.is_empty():
		print("[FATAL] mock 后端不可达: ", mock)
		_restore_files()
		quit(1)
		return
	await _mock_post("/mock/reset", {})

	# 造「活跃进度」：handle_auth_expired 不得清内存态；也避免登录信号链触发自动同步改写本地档
	gm.current_case_id = "case_blood_letter"

	# ---------- T1 登录保存 refresh_token ----------
	await _login(api, auth)
	_check(api.auth_token == "mock-token-a", "T1 登录后内存 token 正确")
	_check(api.refresh_token == "mock-refresh", "T1 登录后内存 refresh_token 正确")
	_check(auth.session_refresh_token == "mock-refresh", "T1 AuthManager 记住 refresh_token")
	var sess1 = _read_json("user://session.json")
	_check(str(sess1.get("refresh_token", "")) == "mock-refresh", "T1 session.json 写入 refresh_token")

	# ---------- T2 401 → 刷新成功 → 原请求重试一次成功 ----------
	await _mock_post("/mock/reset", {"auth": {"expired_tokens": ["mock-token-a"], "refresh_mode": "ok",
		"new_token": "mock-token-refreshed", "new_refresh": "mock-refresh-2", "reset_calls": true}})
	var r2 = await api.get_save_list()
	_check(not r2.get("error", true), "T2 刷新后原请求重试成功")
	_check(api.auth_token == "mock-token-refreshed", "T2 内存 token 已更新")
	_check(api.refresh_token == "mock-refresh-2", "T2 内存 refresh_token 已轮换")
	var sess2 = _read_json("user://session.json")
	_check(str(sess2.get("token", "")) == "mock-token-refreshed" and str(sess2.get("refresh_token", "")) == "mock-refresh-2",
		"T2 session.json 已更新")
	var st2 = await _mock_state()
	_check(_refresh_calls(st2) == 1, "T2 只发出 1 次 refresh", "calls=" + str(_refresh_calls(st2)))
	var paths2 := _log_paths(st2)
	_check(paths2 == ["GET /api/saves", "POST /api/auth/refresh", "GET /api/saves"],
		"T2 时序：401 → refresh → 重试一次", str(paths2))

	# ---------- T3 刷新后仍 401 → 只重试一次，不死循环 ----------
	api.auth_token = "mock-token-a"
	api.refresh_token = "mock-refresh"
	auth.session_token = "mock-token-a"
	auth.session_refresh_token = "mock-refresh"
	await _mock_post("/mock/reset", {"auth": {"expired_tokens": ["mock-token-a", "mock-token-refreshed"],
		"refresh_mode": "ok", "new_token": "mock-token-refreshed", "new_refresh": "mock-refresh-2", "reset_calls": true}})
	var r3 = await api.get_save_list()
	_check(r3.get("error", false), "T3 重试仍 401 → 请求失败")
	var st3 = await _mock_state()
	_check(_refresh_calls(st3) == 1, "T3 只刷新 1 次（无死循环）", "calls=" + str(_refresh_calls(st3)))
	_check(_count_log(st3, "GET /api/saves") == 2, "T3 原请求只重试 1 次（共 2 次）", str(_log_paths(st3)))
	_check(api.auth_token == "" and auth.is_guest(), "T3 刷新失败走降级路径")

	# ---------- T4 刷新被拒（401）→ 降级 + 内存进度保留 + 场景内提示 ----------
	await _login(api, auth)
	gm.current_case_id = "case_blood_letter"
	notif._label.text = ""
	await _mock_post("/mock/reset", {"auth": {"expired_tokens": ["mock-token-a"], "refresh_mode": "reject", "reset_calls": true}})
	var r4 = await api.get_save_list()
	_check(r4.get("error", false), "T4 refresh 被拒 → 请求失败")
	_check(api.auth_token == "" and auth.is_guest(), "T4 refresh 被拒 → 降级游客")
	_check(api.refresh_token == "", "T4 降级后清掉 refresh_token")
	_check(str(gm.current_case_id) == "case_blood_letter", "T4 内存进度保留（未被清空）")
	_check(not FileAccess.file_exists("user://session.json"), "T4 降级后会话已清")
	var st4 = await _mock_state()
	_check(_refresh_calls(st4) == 1, "T4 refresh 只调 1 次", "calls=" + str(_refresh_calls(st4)))
	var toast := str(notif._label.text)
	_check(toast.find("登录已过期") >= 0 and toast.find("重新登录") >= 0, "T4 场景内提示「登录已过期，请重新登录」", toast)

	# ---------- T5 local 模式 501 → 视为不可刷新，走降级 ----------
	await _login(api, auth)
	await _mock_post("/mock/reset", {"auth": {"expired_tokens": ["mock-token-a"], "refresh_mode": "501", "reset_calls": true}})
	var r5 = await api.get_save_list()
	_check(r5.get("error", false), "T5 501 → 请求失败（不当作网络错误重试）")
	_check(api.auth_token == "" and auth.is_guest(), "T5 501 → 走降级路径")
	var st5 = await _mock_state()
	_check(_refresh_calls(st5) == 1, "T5 只尝试 1 次 refresh", "calls=" + str(_refresh_calls(st5)))
	_check(_count_log(st5, "GET /api/saves") == 1, "T5 501 后不重试原请求", str(_log_paths(st5)))

	# ---------- T6 并发 5 个 401 只发出 1 次 refresh ----------
	await _login(api, auth)
	await _mock_post("/mock/reset", {"auth": {"expired_tokens": ["mock-token-a"], "refresh_mode": "ok",
		"new_token": "mock-token-refreshed", "new_refresh": "mock-refresh-2", "delay_ms": 300, "reset_calls": true}})
	_conc_results.clear()
	_conc_done = 0
	for i in 5:
		var t = create_timer(0.0)
		t.timeout.connect(_conc_task.bind(i))
	var done_ok: bool = await _wait_until(func(): return _conc_done >= 5, 15.0)
	_check(done_ok and _conc_done == 5, "T6 5 个并发请求全部返回", "done=" + str(_conc_done))
	var ok_cnt := 0
	for rr in _conc_results:
		if rr is Dictionary and not rr.get("error", true):
			ok_cnt += 1
	_check(ok_cnt == 5, "T6 5 个并发请求全部成功", "ok=" + str(ok_cnt))
	var st6 = await _mock_state()
	_check(_refresh_calls(st6) == 1, "T6 并发 5 个 401 只发出 1 次 refresh", "calls=" + str(_refresh_calls(st6)))
	_check(api.auth_token == "mock-token-refreshed", "T6 令牌已更新")

	# ---------- T7 register 响应带 refresh_token 且被保存 ----------
	await _mock_post("/mock/reset", {})
	api.is_online = true
	await auth.register("mockReg", "reg@example.com", "pw123456")
	_check(api.refresh_token == "mock-refresh-reg", "T7 register 后内存 refresh_token 已保存")
	_check(auth.session_refresh_token == "mock-refresh-reg", "T7 AuthManager 记住 register 的 refresh_token")
	var sess7 = _read_json("user://session.json")
	_check(str(sess7.get("refresh_token", "")) == "mock-refresh-reg", "T7 session.json 保存 register 的 refresh_token")

	# ---------- T8 旧 session.json（无 refresh_token 字段）读取不报错 ----------
	_write_json("user://session.json", {"email": "legacy@example.com", "token": "mock-token-a", "mode": "online"})
	api.auth_token = ""
	api.refresh_token = ""
	api.guest_id = ""
	auth.current_auth_state = auth.AuthState.GUEST
	auth.user_data.clear()
	auth.session_token = ""
	auth.session_refresh_token = ""
	auth._restore_session()
	_check(auth.is_authenticated() and auth.session_token == "mock-token-a", "T8 旧 session.json 正常恢复")
	_check(auth.session_refresh_token == "" and api.refresh_token == "", "T8 无 refresh_token 字段 → 按不可刷新处理")
	await _mock_post("/mock/auth", {"expired_tokens": ["mock-token-a"], "reset_calls": true})
	api.is_online = true
	var r8 = await api.get_save_list()
	_check(r8.get("error", false) and api.auth_token == "", "T8 不可刷新时 401 直接降级（不报错）")
	var st8 = await _mock_state()
	_check(_refresh_calls(st8) == 0, "T8 无 refresh_token 时不发 refresh 请求", "calls=" + str(_refresh_calls(st8)))

	# ---------- T9 降级后离线队列不身份错位 ----------
	await _login(api, auth)
	_check(auth.current_owner_key() == "user:mock@example.com", "T9 登录态归属键 = user:邮箱",
		auth.current_owner_key())
	await _mock_post("/mock/reset", {})
	api._queue_request("upload_save", {"slot": 2, "case_id": "case_blood_letter", "timestamp": 123.0})
	api._queue_request("update_progress", {"case_id": "case_blood_letter", "progress": {"clue_count": 1}})
	var q = api.pending_requests
	var owners_ok: bool = q.size() == 2
	if owners_ok:
		for it in q:
			if str(it.get("owner", "")) != "user:mock@example.com":
				owners_ok = false
	_check(owners_ok, "T9 队列项带归属身份", str(q[0].get("owner", "")) if q.size() > 0 else "empty")
	# 模拟登录过期降级游客：guest_id 仍在 → _has_identity() 为真（旧实现会拿游客身份重放）
	auth.handle_auth_expired()
	api.guest_id = "mock_guest"
	api.is_online = true
	await _mock_post("/mock/reset", {})
	await api.flush_pending()
	var st9 = await _mock_state()
	var leaked := 0
	for p9 in _log_paths(st9):
		if str(p9) == "POST /api/saves" or str(p9).begins_with("PUT /api/progress"):
			leaked += 1
	_check(leaked == 0, "T9 降级后游客身份不重放登录用户的 upload_save / update_progress",
		str(_log_paths(st9)))
	_check(api.pending_requests.size() == 2, "T9 队列项保留等待原身份", "size=" + str(api.pending_requests.size()))
	# 原账号重新登录 → 恢复补传（upload_save 因本地无该槽位被丢弃，update_progress 正常补传）
	await _login(api, auth)
	await _mock_post("/mock/reset", {})
	await api.flush_pending()
	var st9b = await _mock_state()
	_check(_count_log(st9b, "PUT /api/progress/case_blood_letter") == 1, "T9 原身份回来后恢复补传",
		str(_log_paths(st9b)))
	_check(api.pending_requests.is_empty(), "T9 补传后队列清空")

	_restore_files()
	print("[RESULT] t_token_refresh pass=", _pass, " fail=", _fail)
	quit(0 if _fail == 0 else 1)
