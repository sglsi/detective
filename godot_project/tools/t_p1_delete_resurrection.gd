extends SceneTree

## 探针：P1 删档不清队列 → 已删存档复活（修复验证）
## 覆盖：S1 在线失败入队后删档（重试到点不得上传）、S2 上传 in-flight 期间删档（成功后补删云端行）、
##       S3 补删失败记墓碑由 sync 兜底、S4 离线入队+离线删档+残留队列项 flush 必须丢弃、
##       N1~N4 正常删档 / 正常重试 / 删后重存 / 在线删除失败不清队列 不回归。
## 全程指向 tools/mock_backend.py，不触真实后端、不写生产库。
##
## 用法：
##   python3 godot_project/tools/mock_backend.py 5399 &
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project \
##     --script res://tools/t_p1_delete_resurrection.gd

const T1 := 1766000100000

var mock := ""
var _pass := 0
var _fail := 0
var _failed_msgs: Array = []
var _warnings: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("[PASS] ", label, ("  " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("[FAIL] ", label, ("  " + detail) if detail != "" else "")

func _http(method: int, url: String, body: Dictionary = {}, extra_headers: PackedStringArray = PackedStringArray()) -> Dictionary:
	var http := HTTPRequest.new()
	root.add_child(http)
	http.timeout = 5.0
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	for h in extra_headers:
		headers.append(h)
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

func _state() -> Dictionary:
	var st: Dictionary = await _http(HTTPClient.METHOD_GET, mock + "/mock/state")
	return st.get("data", {}) as Dictionary

func _mock_reset(body: Dictionary = {}) -> void:
	var b := {"server_now_ms": T1}
	for k in body:
		b[k] = body[k]
	await _http(HTTPClient.METHOD_POST, mock + "/mock/reset", b)

func _mock_fault(fault: Dictionary) -> void:
	await _http(HTTPClient.METHOD_POST, mock + "/mock/fault", fault)

func _uploads() -> int:
	var st: Dictionary = await _state()
	return (st.get("uploads", []) as Array).size()

func _cloud_has(slot: String) -> bool:
	var st: Dictionary = await _state()
	return (st.get("cloud", {}) as Dictionary).has(slot)

func _cloud_row(slot: String) -> Dictionary:
	var st: Dictionary = await _state()
	var c: Dictionary = st.get("cloud", {})
	return c.get(slot, {}) as Dictionary

func _count(method: String, path: String) -> int:
	var st: Dictionary = await _state()
	var n := 0
	for e in (st.get("log", []) as Array):
		if str(e.get("method", "")) == method and str(e.get("path", "")) == path:
			n += 1
	return n

func _wait_until(pred: Callable, timeout: float = 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if bool(pred.call()):
			return true
		await create_timer(0.05).timeout
	return bool(pred.call())

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	return d if d is Dictionary else {}

func _run() -> void:
	mock = OS.get_environment("MOCK_URL")
	if mock.is_empty():
		mock = "http://127.0.0.1:5399"
	var api = root.get_node_or_null("APIManager")
	var auth = root.get_node_or_null("AuthManager")
	var gm = root.get_node_or_null("GameManager")
	var sm = root.get_node_or_null("SaveManager")
	var settings = root.get_node_or_null("SettingsManager")
	var ui_bus = root.get_node_or_null("UIEventBus")
	if api == null or auth == null or gm == null or sm == null or settings == null:
		print("[FAIL] 缺少 autoload")
		quit(1)
		return

	settings.set_setting("auto_save_enabled", false)
	if api._probe_timer != null:
		api._probe_timer.stop()
	await create_timer(6.5).timeout

	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": "mock_user_a", "username": "mockA", "email": "mock@example.com"}
	auth.session_token = "mock-token-a"
	api.base_url = mock
	api.auth_token = "mock-token-a"
	api.guest_id = "probe-guest-p1"
	api.is_online = true
	api.max_retries = 2
	api.retry_delay_scale = 0.02
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_case_id = "case_p1"
	gm.current_scene_id = "scene_init"
	gm.current_slot = 0
	gm.is_guest = false
	sm.last_save_result = {}
	for i in 3:
		sm.clear_slot_local(i)
		if sm.is_pending_cloud_delete(i):
			sm._mark_pending_cloud_delete(i, false)

	sm.save_sync_failed.connect(func(msg): _failed_msgs.append(str(msg)))
	if ui_bus != null:
		ui_bus.show_warning.connect(func(msg, _d): _warnings.append(str(msg)))

	# ================= S1：在线失败入队 → 删档 → 重试到点不得上传 =================
	await _mock_reset({"fault": {"upload": [500]}})
	api.max_retries = 2
	api.retry_delay_scale = 0.4     # 首次重试 ~1.2s，留出删档窗口
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_scene_id = "scene_s1"
	var r: Dictionary = await sm.save_game()
	_check(str(r.get("status", "")) == sm.STATUS_CLOUD_FAILED, "S1-1 首次 500 → cloud_failed", str(r.get("status", "")))
	_check(api.get_pending_count() == 1, "S1-2 已进入重试队列", str(api.get_pending_count()))
	_check(FileAccess.file_exists(sm.slot_path(0)), "S1-3 本地档已写")
	var cres: Dictionary = await sm.clear_slot(0)
	_check(not bool(cres.get("error", true)), "S1-4 删档成功", str(cres.get("message", "")))
	_check(api.get_pending_count() == 0, "S1-5 删档同时清掉待补传上传项", str(api.get_pending_count()))
	var ok: bool = await _wait_until(func(): return not api._upload_retry_running, 8.0)
	_check(ok, "S1-6 重试循环退出")
	_check(await _uploads() == 0, "S1-7 没有任何成功上传（已删档没被传回云端）", str(await _uploads()))
	_check(await _count("POST", "/api/saves") == 1, "S1-8 只发了首次那 1 次上传请求", str(await _count("POST", "/api/saves")))
	_check(not await _cloud_has("0"), "S1-9 云端无该槽位")
	_check(not FileAccess.file_exists(sm.slot_path(0)), "S1-10 本地无档")
	_check(not sm.is_pending_cloud_delete(0), "S1-11 无墓碑")
	await sm.sync_from_server(true)
	_check(not await _cloud_has("0") and not bool(sm.get_slot_meta(0).get("exists", true)),
		"S1-12 sync 后槽位仍为空（不复活）")
	_check(not FileAccess.file_exists(sm.slot_path(0)), "S1-13 sync 后本地也没被回填")

	# ================= S2：上传 in-flight 期间删档 → 成功后补删云端行 =================
	await _mock_reset({"cloud": {"0": {"case_id": "case_s2", "scene_id": "scene_s2", "slot": 0, "timestamp": 1766000000}}})
	sm.clear_slot_local(0)
	if sm.is_pending_cloud_delete(0):
		sm._mark_pending_cloud_delete(0, false)
	var del_before: int = await _count("DELETE", "/api/saves/slot/0")
	await sm._on_upload_retry_succeeded(0, "2026-01-01T00:00:00.000Z", 1.0)
	_check(not await _cloud_has("0"), "S2-1 本地已无档 → 补传成功后云端行被补删")
	_check(await _count("DELETE", "/api/saves/slot/0") == del_before + 1, "S2-2 发出了 1 次 DELETE",
		str(await _count("DELETE", "/api/saves/slot/0")))
	_check(not sm.is_pending_cloud_delete(0), "S2-3 补删成功不记墓碑")

	# ================= S3：补删失败 → 记墓碑 → sync 兜底补删 =================
	await _mock_reset({"cloud": {"0": {"case_id": "case_s3", "scene_id": "scene_s3", "slot": 0, "timestamp": 1766000000}}})
	await _mock_fault({"delete": [500]})
	sm.clear_slot_local(0)
	if sm.is_pending_cloud_delete(0):
		sm._mark_pending_cloud_delete(0, false)
	await sm._on_upload_retry_succeeded(0, "2026-01-01T00:00:00.000Z", 1.0)
	_check(await _cloud_has("0"), "S3-1 补删失败云端行仍在")
	_check(sm.is_pending_cloud_delete(0), "S3-2 补删失败已记墓碑（交给 sync 兜底）")
	await _mock_fault({"delete": []})
	await sm.sync_from_server(true)
	_check(not await _cloud_has("0"), "S3-3 sync 补删云端行")
	_check(not sm.is_pending_cloud_delete(0), "S3-4 补删成功后墓碑解除")

	# ================= S4：离线入队 + 离线删档 → 残留队列项 flush 必须丢弃 =================
	api.base_url = "http://127.0.0.1:1"
	api.is_online = false
	api.max_retries = 2
	api.retry_delay_scale = 0.02
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_scene_id = "scene_s4"
	var r4: Dictionary = await sm.save_game()
	_check(str(r4.get("status", "")) == sm.STATUS_QUEUED, "S4-1 离线存档 → queued", str(r4.get("status", "")))
	_check(api.get_pending_count() == 1, "S4-2 离线入队 1 条", str(api.get_pending_count()))
	var d4: Dictionary = await sm.clear_slot(0)
	_check(not bool(d4.get("error", true)) and bool(d4.get("cloud_pending", false)) and sm.is_pending_cloud_delete(0),
		"S4-3 离线删档记墓碑", str(d4.get("message", "")))
	_check(api.get_pending_count() == 0, "S4-4 删档同时清掉离线队列项", str(api.get_pending_count()))
	# 模拟修复前落盘的残留队列项：flush 必须丢弃而不是上传
	api._queue_request("upload_save", {"case_id": "case_s4", "scene_id": "scene_s4", "slot": 0, "timestamp": 1766000000})
	_check(api.get_pending_count() == 1, "S4-5 前置：构造残留 upload_save 队列项", str(api.get_pending_count()))
	await _mock_reset({})
	api.base_url = mock
	api.is_online = true
	await api.flush_pending()
	_check(api.get_pending_count() == 0, "S4-6 flush 丢弃墓碑槽位的待补传项", str(api.get_pending_count()))
	_check(await _uploads() == 0, "S4-7 没有把已删档传回云端", str(await _uploads()))
	_check(not await _cloud_has("0"), "S4-8 云端无该槽位")
	await sm.sync_from_server(true)
	_check(not FileAccess.file_exists(sm.slot_path(0)) and not bool(sm.get_slot_meta(0).get("exists", true)),
		"S4-9 sync 后槽位仍为空（不复活）")

	# ================= N1：正常删档（队列空）不回归 =================
	await _mock_reset({})
	api.max_retries = 2
	api.retry_delay_scale = 0.02
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_scene_id = "scene_n1"
	var rn: Dictionary = await sm.save_game()
	_check(str(rn.get("status", "")) == sm.STATUS_SYNCED, "N1-1 正常存档 synced", str(rn.get("status", "")))
	var cn: Dictionary = await sm.clear_slot(0)
	_check(not bool(cn.get("error", true)) and bool(cn.get("cloud_deleted", false)), "N1-2 正常删档成功")
	_check(not await _cloud_has("0"), "N1-3 云端已删")
	_check(api.get_pending_count() == 0, "N1-4 队列为空")

	# ================= N2：正常重试成功路径不回归 =================
	await _mock_reset({"fault": {"upload": [500]}})
	api.retry_delay_scale = 0.05
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_scene_id = "scene_n2"
	var rn2: Dictionary = await sm.save_game()
	_check(str(rn2.get("status", "")) == sm.STATUS_CLOUD_FAILED and api.get_pending_count() == 1,
		"N2-1 500 入队", str(rn2.get("status", "")))
	var ok2: bool = await _wait_until(func(): return api.get_pending_count() == 0, 8.0)
	_check(ok2, "N2-2 重试成功后队列清空")
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_SYNCED, "N2-3 状态回 synced",
		str(sm.last_save_result.get("status", "")))
	_check(await _uploads() == 1, "N2-4 成功上传 1 份", str(await _uploads()))

	# ================= N3：删档后同槽位重新存档，不被墓碑/残留队列误伤 =================
	await _mock_reset({})
	api.base_url = "http://127.0.0.1:1"
	api.is_online = false
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_scene_id = "scene_n3_v1"
	await sm.save_game()
	var c3: Dictionary = await sm.clear_slot(0)
	_check(sm.is_pending_cloud_delete(0), "N3-1 前置：离线删档留墓碑", str(c3.get("message", "")))
	gm.current_scene_id = "scene_n3_v2"
	var r3: Dictionary = await sm.save_game()
	_check(str(r3.get("status", "")) == sm.STATUS_QUEUED, "N3-2 删后新存档 queued", str(r3.get("status", "")))
	_check(not sm.is_pending_cloud_delete(0), "N3-3 新存档清掉墓碑")
	_check(api.get_pending_count() == 1, "N3-4 队列只有新档 1 条", str(api.get_pending_count()))
	await _mock_reset({})
	api.base_url = mock
	api.is_online = true
	await api.flush_pending()
	_check(api.get_pending_count() == 0, "N3-5 flush 后队列清空", str(api.get_pending_count()))
	var row3: Dictionary = await _cloud_row("0")
	_check(str(row3.get("scene_id", "")) == "scene_n3_v2", "N3-6 云端是新档 scene_n3_v2", str(row3.get("scene_id", "")))
	_check(await _uploads() == 1, "N3-7 只上传了 1 份（新档）", str(await _uploads()))
	await sm.sync_from_server(true)
	var local3 := _read_json(sm.slot_path(0))
	_check(str(local3.get("scene_id", "")) == "scene_n3_v2", "N3-8 同步后本地仍是新档", str(local3.get("scene_id", "")))

	# ================= N4：在线删除失败不清队列（档还在，仍要补传） =================
	await _mock_reset({"fault": {"upload": [500], "delete": [500]}})
	api.max_retries = 2
	api.retry_delay_scale = 0.4
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_scene_id = "scene_n4"
	await sm.save_game()
	_check(api.get_pending_count() == 1, "N4-1 上传 500 入队", str(api.get_pending_count()))
	var c4: Dictionary = await sm.clear_slot(0)
	_check(bool(c4.get("error", true)), "N4-2 在线删除失败返回 error", str(c4.get("message", "")))
	_check(FileAccess.file_exists(sm.slot_path(0)), "N4-3 本地档保留")
	_check(api.get_pending_count() == 1, "N4-4 删除失败不清队列（档还在，仍要补传）", str(api.get_pending_count()))
	var ok4: bool = await _wait_until(func(): return api.get_pending_count() == 0, 8.0)
	_check(ok4, "N4-5 重试成功补传（档没丢）")
	_check(await _cloud_has("0"), "N4-6 云端有档")
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_SYNCED, "N4-7 状态 synced",
		str(sm.last_save_result.get("status", "")))

	# ================= 收尾 =================
	api.base_url = mock
	api.is_online = true
	api.max_retries = 2
	api.retry_delay_scale = 1.0
	api.pending_requests.clear()
	api._save_pending_queue()
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	for i in 3:
		sm.clear_slot_local(i)
		if sm.is_pending_cloud_delete(i):
			sm._mark_pending_cloud_delete(i, false)
	await _mock_fault({"upload": [], "delete": []})
	await _mock_reset({})
	sm.last_save_result = {}

	print("P1_DELETE_RESURRECTION_RESULT pass=", _pass, " fail=", _fail)
	if _fail == 0:
		print("P1_DELETE_RESURRECTION_OK")
	quit(0 if _fail == 0 else 1)
