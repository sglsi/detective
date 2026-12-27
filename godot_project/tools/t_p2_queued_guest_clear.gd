extends SceneTree

## 探针：P2 三项（本轮）—— ① queued 离线存档补传成功后如实翻 synced + 发信号
## ② clear_slot 游客门禁（拒绝、不删云端/本地、不记墓碑） ③ 补传失败耗尽不误翻 synced。
## 全程指向 tools/mock_backend.py，不触真实后端、不写生产库。
##
## 用法：
##   python3 godot_project/tools/mock_backend.py 5399 &
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project \
##     --script res://tools/t_p2_queued_guest_clear.gd

const T1 := 1766000100000
const CLOUD_SLOT0 := {"0": {"case_id": "guest_row", "scene_id": "scene_g", "slot": 0, "timestamp": 1766000000}}

var mock := ""
var _pass := 0
var _fail := 0
var _exhausted: Array = []
var _sig_local: Array = []
var _sig_bus: Array = []

func _initialize() -> void:
	call_deferred("_run")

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
	http.timeout = 5.0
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

func _cloud_has(slot: String) -> bool:
	var st: Dictionary = await _state()
	return (st.get("cloud", {}) as Dictionary).has(slot)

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

func _local(sm, slot: int) -> Dictionary:
	return sm._read_slot_json(sm.slot_path(slot))

func _run() -> void:
	mock = OS.get_environment("MOCK_URL")
	if mock.is_empty():
		mock = "http://127.0.0.1:5399"
	var api = root.get_node_or_null("APIManager")
	var auth = root.get_node_or_null("AuthManager")
	var gm = root.get_node_or_null("GameManager")
	var sm = root.get_node_or_null("SaveManager")
	var settings = root.get_node_or_null("SettingsManager")
	var bus = root.get_node_or_null("SystemEventBus")
	if api == null or auth == null or gm == null or sm == null or settings == null:
		print("[FAIL] 缺少 autoload")
		quit(1)
		return
	if not mock.begins_with("http://127.0.0.1:") and not mock.begins_with("http://localhost:"):
		print("[FAIL] 防呆：探针只允许连本机 mock，拒绝 ", mock)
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
	api.guest_id = "probe-guest-p2b"
	api.is_online = true
	api.max_retries = 1
	api.retry_delay_scale = 0.02
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_case_id = "case_p2b"
	gm.current_scene_id = "scene_q"
	gm.current_slot = 0
	gm.is_guest = false
	sm.last_save_result = {}
	for i in 3:
		sm.clear_slot_local(i)
		if sm.is_pending_cloud_delete(i):
			sm._mark_pending_cloud_delete(i, false)

	api.upload_retry_exhausted.connect(func(attempts, slot): _exhausted.append([attempts, slot]))
	sm.game_saved.connect(func(sid, ts): _sig_local.append([str(sid), int(ts)]))
	if bus != null:
		bus.game_saved.connect(func(sid, ts): _sig_bus.append([str(sid), int(ts)]))

	# ================= 1. queued → 补传成功 → synced =================
	await _mock_reset()
	api.base_url = "http://127.0.0.1:1"
	api.is_online = false
	gm.current_scene_id = "scene_q1"
	var r1: Dictionary = await sm.save_game()
	_check(str(r1.get("status", "")) == sm.STATUS_QUEUED, "Q1 离线存档 → 状态 queued", str(r1.get("status", "")))
	_check(bool(r1.get("queued", false)) and not bool(r1.get("synced", true)), "Q2 queued=true synced=false")
	_check(str(r1.get("text", "")) == sm.status_text(sm.STATUS_QUEUED), "Q3 queued 文案正确", str(r1.get("text", "")))
	_check(api.get_pending_count() == 1, "Q4 离线存档已入补传队列", str(api.get_pending_count()))
	_check(bool(_local(sm, 0).get("local_dirty", false)), "Q5 本地档 local_dirty=true")
	_check(str(_local(sm, 0).get("server_updated_at", "")) == "", "Q6 本地档还没有 server_updated_at")

	var local_sig_before := _sig_local.size()
	var bus_sig_before := _sig_bus.size()
	api.base_url = mock
	api.is_online = true
	await api.flush_pending()
	var st1: Dictionary = sm.last_save_result
	_check(str(st1.get("status", "")) == sm.STATUS_SYNCED, "Q7 补传成功 → 状态翻 synced", str(st1.get("status", "")))
	_check(bool(st1.get("synced", false)) and not bool(st1.get("queued", true)) and not bool(st1.get("error", true)),
		"Q8 synced=true queued=false error=false", str(st1))
	_check(str(st1.get("text", "")) == sm.status_text(sm.STATUS_SYNCED), "Q9 文案翻成 synced", str(st1.get("text", "")))
	_check(bool(st1.get("local_saved", false)), "Q10 local_saved 保持 true")
	_check(not str(st1.get("server_updated_at", "")).is_empty(), "Q11 server_updated_at 已写入结果",
		str(st1.get("server_updated_at", "")))
	_check(str(st1.get("save_id", "")) != "local_queued" and not str(st1.get("save_id", "")).is_empty(),
		"Q12 save_id 不再是 local_queued", str(st1.get("save_id", "")))
	_check(not bool(_local(sm, 0).get("local_dirty", true)), "Q13 本地档 local_dirty=false")
	_check(not str(_local(sm, 0).get("server_updated_at", "")).is_empty(), "Q14 本地档已记 server_updated_at")
	_check(await _cloud_has("0"), "Q15 云端已有该槽位")
	_check(api.get_pending_count() == 0, "Q16 补传队列已清空", str(api.get_pending_count()))
	_check(_sig_local.size() == local_sig_before + 1, "Q17 翻转后发了 game_saved 信号（SaveManager）",
		str(_sig_local.size()) + " vs " + str(local_sig_before))
	_check(_sig_bus.size() == bus_sig_before + 1, "Q18 翻转后发了 game_saved 信号（SystemEventBus）",
		str(_sig_bus.size()) + " vs " + str(bus_sig_before))

	# ================= 2. queued → 补传一直失败耗尽 → 不翻 synced =================
	await _mock_reset()
	api.base_url = "http://127.0.0.1:1"
	api.is_online = false
	gm.current_scene_id = "scene_q2"
	var r2: Dictionary = await sm.save_game()
	_check(str(r2.get("status", "")) == sm.STATUS_QUEUED, "E1 再次离线存档 → queued", str(r2.get("status", "")))
	api.base_url = mock
	api.is_online = true
	await _mock_fault({"upload": [500, 500, 500]})
	await api.flush_pending()
	_check(str(sm.last_save_result.get("status", "")) != sm.STATUS_SYNCED, "E2 补传失败 → 状态不为 synced",
		str(sm.last_save_result.get("status", "")))
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_QUEUED, "E3 补传失败仍保持 queued",
		str(sm.last_save_result.get("status", "")))
	_check(not await _cloud_has("0"), "E4 云端仍无该槽位")
	_check(api.get_pending_count() >= 1, "E5 失败项仍在队列", str(api.get_pending_count()))
	_exhausted.clear()
	api.start_upload_retry()
	var done: bool = await _wait_until(func(): return not _exhausted.is_empty(), 8.0)
	_check(done, "E6 重试耗尽触发了 upload_retry_exhausted", str(_exhausted))
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_QUEUED, "E7 耗尽后状态仍为 queued（不误翻 synced）",
		str(sm.last_save_result.get("status", "")))
	_check(not await _cloud_has("0"), "E8 耗尽后云端仍无该槽位")
	api.pending_requests.clear()
	api._save_pending_queue()
	api._upload_retry_running = false

	# ================= 3. cloud_failed → 补传成功 → synced（既有路径不回归） =================
	await _mock_reset({"fault": {"upload": [500]}})
	api.retry_delay_scale = 5.0
	gm.current_scene_id = "scene_q3"
	var r3: Dictionary = await sm.save_game()
	_check(str(r3.get("status", "")) == sm.STATUS_CLOUD_FAILED, "F1 在线上传 500 → cloud_failed", str(r3.get("status", "")))
	await _mock_fault({"upload": []})
	await api.flush_pending()
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_SYNCED, "F2 cloud_failed 补传成功 → synced",
		str(sm.last_save_result.get("status", "")))
	_check(await _cloud_has("0"), "F3 云端已有该槽位")
	api.retry_delay_scale = 0.02
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()

	# ================= 4. clear_slot 游客门禁 =================
	for i in 3:
		sm.clear_slot_local(i)
		if sm.is_pending_cloud_delete(i):
			sm._mark_pending_cloud_delete(i, false)
	await _mock_reset({"cloud": CLOUD_SLOT0})
	auth.current_auth_state = auth.AuthState.GUEST
	auth.user_data = {}
	auth.session_token = ""
	api.auth_token = ""
	api.guest_id = "probe-guest-g1"
	api.base_url = mock
	api.is_online = true
	gm.is_guest = true
	sm._write_slot_file(0, {"case_id": "guest_local", "scene_id": "scene_g", "slot": 0, "timestamp": 1766000010.0}, false)
	_check(FileAccess.file_exists(sm.slot_path(0)), "G1 前置：游客本地档已写入")
	var del_before: int = await _count("DELETE", "/api/saves/slot/0")
	var g1: Dictionary = await sm.clear_slot(0)
	_check(bool(g1.get("error", false)), "G2 游客 clear_slot → error=true", str(g1))
	_check(str(g1.get("message", "")) == sm.GUEST_BLOCKED_TEXT, "G3 游客 clear_slot 返回可读提示",
		str(g1.get("message", "")))
	_check(FileAccess.file_exists(sm.slot_path(0)), "G4 游客 clear_slot 不动本地档")
	_check(await _count("DELETE", "/api/saves/slot/0") == del_before, "G5 游客 clear_slot 未发云端 DELETE 请求")
	_check(await _cloud_has("0"), "G6 游客 clear_slot 未删云端 guest 行")
	_check(not sm.is_pending_cloud_delete(0), "G7 游客 clear_slot 不记墓碑")

	api.is_online = false
	var g2: Dictionary = await sm.clear_slot(0)
	_check(bool(g2.get("error", false)) and str(g2.get("message", "")) == sm.GUEST_BLOCKED_TEXT,
		"G8 游客离线 clear_slot 同样被拒", str(g2))
	_check(not sm.is_pending_cloud_delete(0), "G9 游客离线 clear_slot 不记墓碑")
	_check(FileAccess.file_exists(sm.slot_path(0)), "G10 游客离线 clear_slot 不动本地档")
	api.is_online = true

	var removed: int = sm.clear_slot_local(0)
	_check(removed >= 1 and not FileAccess.file_exists(sm.slot_path(0)), "G11 游客仍可用 clear_slot_local 清本地", str(removed))

	# ================= 5. 登录态删档不回归 =================
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": "mock_user_a", "username": "mockA", "email": "mock@example.com"}
	auth.session_token = "mock-token-a"
	api.auth_token = "mock-token-a"
	api.guest_id = "probe-guest-p2b"
	gm.is_guest = false
	await _mock_reset({"cloud": CLOUD_SLOT0})
	sm._write_slot_file(0, {"case_id": "user_local", "scene_id": "scene_u", "slot": 0, "timestamp": 1766000020.0}, false)
	var l1: Dictionary = await sm.clear_slot(0)
	_check(not bool(l1.get("error", true)), "L1 登录态在线 clear_slot 成功", str(l1))
	_check(bool(l1.get("cloud_deleted", false)), "L2 登录态在线 clear_slot 删了云端行")
	_check(not FileAccess.file_exists(sm.slot_path(0)), "L3 登录态在线 clear_slot 删了本地档")
	_check(not await _cloud_has("0"), "L4 云端行确实消失")
	_check(not sm.is_pending_cloud_delete(0), "L5 登录态在线删档无墓碑")

	await _mock_reset({"cloud": CLOUD_SLOT0})
	sm._write_slot_file(0, {"case_id": "user_local2", "scene_id": "scene_u", "slot": 0, "timestamp": 1766000030.0}, false)
	api.is_online = false
	var l2: Dictionary = await sm.clear_slot(0)
	_check(not bool(l2.get("error", true)) and bool(l2.get("cloud_pending", false)),
		"L6 登录态离线删档 → 记墓碑待补删", str(l2))
	_check(sm.is_pending_cloud_delete(0), "L7 登录态离线删档已记墓碑")
	_check(not FileAccess.file_exists(sm.slot_path(0)), "L8 登录态离线删档删了本地档")
	api.is_online = true
	sm._flush_pending_cloud_deletes()
	_check(not await _cloud_has("0") and not sm.is_pending_cloud_delete(0), "L9 联网后补删云端并清墓碑")

	# 收尾清理
	for i in 3:
		sm.clear_slot_local(i)
		if sm.is_pending_cloud_delete(i):
			sm._mark_pending_cloud_delete(i, false)
	api.pending_requests.clear()
	api._save_pending_queue()
	api.auth_token = ""
	api.guest_id = ""
	api.is_online = false
	api.base_url = "http://127.0.0.1:1"
	sm.last_save_result = {}

	print("ASSERT pass=", _pass, " fail=", _fail)
	if _fail == 0:
		print("P2_QUEUED_GUEST_CLEAR_OK")
	quit(0 if _fail == 0 else 1)
