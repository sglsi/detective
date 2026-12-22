extends SceneTree

## 探针：P2 三项 —— ① 在线上传失败入队 + 有限退避重试 ② save_game() 调用方 await/反馈
## ③ clear_slot 云端删除（DELETE /api/saves/slot/:slot）+ 墓碑不复活。
## 全程指向 tools/mock_backend.py，不触真实后端、不写生产库。
##
## 用法：
##   python3 godot_project/tools/mock_backend.py 5399 &
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project \
##     --script res://tools/t_p2_retry_delete.gd

const T1 := 1766000100000
const SLOT0_CLOUD := {"0": {"case_id": "case_a", "scene_id": "scene_a", "slot": 0, "timestamp": 1766000000}}

var mock := ""
var _pass := 0
var _fail := 0
var _failed_msgs: Array = []
var _warnings: Array = []
var _exhausted: Array = []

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

## mock 请求日志里某 method + path 的命中次数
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
	var badge = root.get_node_or_null("BadgeSystem")
	var settings = root.get_node_or_null("SettingsManager")
	var ui_bus = root.get_node_or_null("UIEventBus")
	if api == null or auth == null or gm == null or sm == null or badge == null or settings == null:
		print("[FAIL] 缺少 autoload")
		quit(1)
		return

	settings.set_setting("auto_save_enabled", false)
	if api._probe_timer != null:
		api._probe_timer.stop()
	# 等启动期健康探测（失败后 5s 重试一次）跑完，避免用例中途翻 is_online
	await create_timer(6.5).timeout

	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": "mock_user_a", "username": "mockA", "email": "mock@example.com"}
	auth.session_token = "mock-token-a"
	api.base_url = mock
	api.auth_token = "mock-token-a"
	api.guest_id = "probe-guest-p2"
	api.is_online = true
	api.max_retries = 2
	api.retry_delay_scale = 0.02
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_case_id = "case_p2"
	gm.current_scene_id = "scene_v1"
	gm.current_slot = 0
	gm.is_guest = false
	sm.last_save_result = {}
	for i in 3:
		sm.clear_slot_local(i)
		if sm.is_pending_cloud_delete(i):
			sm._mark_pending_cloud_delete(i, false)

	sm.save_sync_failed.connect(func(msg): _failed_msgs.append(str(msg)))
	api.upload_retry_exhausted.connect(func(attempts, slot): _exhausted.append([attempts, slot]))
	if ui_bus != null:
		ui_bus.show_warning.connect(func(msg, _d): _warnings.append(str(msg)))

	# ================= 1. 上传失败入队 + 有限重试 =================

	# ---------- A：首次 500 → 入队 → 重试成功 → synced ----------
	await _mock_reset({"fault": {"upload": [500]}})
	gm.current_scene_id = "scene_a"
	var r: Dictionary = await sm.save_game()
	_check(str(r.get("status", "")) == sm.STATUS_CLOUD_FAILED, "A1 首次上传 500 → 状态 cloud_failed", str(r.get("status", "")))
	_check(bool(r.get("local_saved", false)), "A2 本地仍已写入")
	_check(api.get_pending_count() == 1, "A3 失败后已进入重试队列", str(api.get_pending_count()))
	_check(api._upload_retry_running, "A4 重试循环已启动")
	var ok: bool = await _wait_until(func(): return api.get_pending_count() == 0, 6.0)
	_check(ok, "A5 重试成功后队列清空")
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_SYNCED, "A6 状态回到 synced", str(sm.last_save_result.get("status", "")))
	_check(await _count("POST", "/api/saves") == 2, "A7 共 2 次上传尝试（1 失败 + 1 成功）", str(await _count("POST", "/api/saves")))
	_check(await _uploads() == 1, "A8 云端只有 1 份成功上传", str(await _uploads()))
	var local := _read_json(sm.slot_path(0))
	_check(str(local.get("server_updated_at", "")) != "" and bool(local.get("local_dirty", true)) == false,
		"A9 重试成功后回填服务端时间并清 dirty")
	_check(bool(sm.last_save_result.get("synced", false)), "A10 last_save_result.synced=true")
	_check(api.retry_attempts_done == 1, "A11 实际重试次数=1", str(api.retry_attempts_done))

	# ---------- B：连续失败到 max_retries → 停止重试、保持 cloud_failed ----------
	await _mock_reset({"fault": {"upload": [500, 500, 500, 500]}})
	api.max_retries = 2
	api.retry_attempts_done = 0
	_failed_msgs.clear()
	_warnings.clear()
	_exhausted.clear()
	gm.current_scene_id = "scene_b"
	r = await sm.save_game()
	_check(str(r.get("status", "")) == sm.STATUS_CLOUD_FAILED, "B1 首次失败 → cloud_failed")
	ok = await _wait_until(func(): return not api._upload_retry_running, 8.0)
	_check(ok, "B2 重试循环有终止（没有无限重试）")
	_check(api.retry_attempts_done == 2, "B3 恰好重试 max_retries=2 次", str(api.retry_attempts_done))
	_check(await _count("POST", "/api/saves") == 3, "B4 总尝试 3 次（首次 + 2 重试）", str(await _count("POST", "/api/saves")))
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_CLOUD_FAILED, "B5 耗尽后仍是 cloud_failed（不假装成功）")
	_check(api.get_pending_count() == 1, "B6 队列项保留，等联网恢复补传", str(api.get_pending_count()))
	_check(_exhausted.size() == 1 and int(_exhausted[0][0]) == 2, "B7 广播 upload_retry_exhausted(2)", str(_exhausted))
	_check(_warnings.size() >= 1, "B8 耗尽有可读提示", str(_warnings))
	_check(await _uploads() == 0, "B9 云端没有假成功记录", str(await _uploads()))

	# ---------- E：联网恢复触发 flush（用 B 留下的队列） ----------
	await _mock_fault({"upload": []})
	api.is_online = true
	api.connectivity_changed.emit(true)
	ok = await _wait_until(func(): return api.get_pending_count() == 0, 8.0)
	_check(ok, "E1 联网恢复后队列被 flush 清空")
	var row := await _cloud_row("0")
	_check(str(row.get("scene_id", "")) == "scene_b", "E2 云端收到的是被补传的那份（scene_b）", str(row.get("scene_id", "")))
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_SYNCED, "E3 补传成功后状态回 synced", str(sm.last_save_result.get("status", "")))
	_check(await _uploads() >= 1, "E4 补传真的发生了上传", str(await _uploads()))

	# ---------- C：401 不重试（重试次数 0、不入队） ----------
	await _mock_reset({"fault": {"upload": [401]}})
	api.auth_token = "mock-token-a"
	api.guest_id = "probe-guest-p2"
	api.is_online = true
	api.max_retries = 2
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_scene_id = "scene_c"
	r = await sm.save_game()
	_check(str(r.get("status", "")) == sm.STATUS_CLOUD_FAILED, "C1 401 → cloud_failed")
	_check(api.get_pending_count() == 0, "C2 401 不入重试队列", str(api.get_pending_count()))
	_check(api.retry_attempts_done == 0, "C3 401 不重试（重试次数为 0）", str(api.retry_attempts_done))
	_check(not api._upload_retry_running, "C4 未启动重试循环")
	_check(await _count("POST", "/api/saves") == 1, "C5 只发了 1 次上传请求", str(await _count("POST", "/api/saves")))
	# 401 触发 auth_expired（清令牌/降级游客）→ 恢复探针身份
	await create_timer(0.2).timeout
	api.auth_token = "mock-token-a"
	api.guest_id = "probe-guest-p2"
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.session_token = "mock-token-a"
	gm.is_guest = false

	# ---------- D：重试期间玩家又保存 → 最终上传最新内容 ----------
	await _mock_reset({"fault": {"upload": [500, 500]}})
	api.max_retries = 2
	api.retry_delay_scale = 0.25
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_scene_id = "scene_d1"
	r = await sm.save_game()
	_check(api.get_pending_count() == 1, "D1 第 1 次保存失败入队", str(api.get_pending_count()))
	gm.current_scene_id = "scene_d2"
	r = await sm.save_game()
	_check(api.get_pending_count() == 1, "D2 同槽位去重：队列仍只有 1 条", str(api.get_pending_count()))
	var qitem: Dictionary = api._find_pending_upload(0)
	_check(str((qitem.get("data", {}) as Dictionary).get("scene_id", "")) == "scene_d2",
		"D3 队列项已被替换为最新内容", str((qitem.get("data", {}) as Dictionary).get("scene_id", "")))
	ok = await _wait_until(func(): return api.get_pending_count() == 0, 8.0)
	_check(ok, "D4 重试成功后队列清空")
	_check(await _uploads() == 1, "D5 只成功上传 1 份（没重复上传/没旧档覆盖）", str(await _uploads()))
	row = await _cloud_row("0")
	_check(str(row.get("scene_id", "")) == "scene_d2", "D6 云端最终是最新内容 scene_d2", str(row.get("scene_id", "")))
	_check(await _count("POST", "/api/saves") == 3, "D7 上传尝试 3 次（2 失败 + 1 成功）", str(await _count("POST", "/api/saves")))

	# ---------- F：直传成功清掉旧队列项（旧档不会在 flush 时盖回新档） ----------
	await _mock_reset({"fault": {"upload": [500]}})
	api.retry_delay_scale = 0.5
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_scene_id = "scene_f1"
	r = await sm.save_game()
	_check(api.get_pending_count() == 1, "F1 首次失败入队", str(api.get_pending_count()))
	gm.current_scene_id = "scene_f2"
	r = await sm.save_game()
	_check(str(r.get("status", "")) == sm.STATUS_SYNCED, "F2 第二次保存直传成功")
	_check(api.get_pending_count() == 0, "F3 直传成功后清掉该槽位的旧待补传项", str(api.get_pending_count()))
	ok = await _wait_until(func(): return not api._upload_retry_running, 6.0)
	_check(ok, "F4 重试循环因队列为空退出")
	_check(await _uploads() == 1, "F5 只上传了成功那份", str(await _uploads()))
	row = await _cloud_row("0")
	_check(str(row.get("scene_id", "")) == "scene_f2", "F6 云端是 scene_f2（旧档没盖回来）", str(row.get("scene_id", "")))

	# ================= 3. clear_slot 删除云端 + 本地 =================
	api.max_retries = 2
	api.retry_delay_scale = 0.02
	api.pending_requests.clear()
	api._save_pending_queue()
	api._upload_retry_running = false

	# ---------- G：删档同时清云端与本地（主档/.bak/.tmp），且 sync 不复活 ----------
	await _mock_reset({})
	gm.current_scene_id = "scene_g"
	await sm.save_to_slot(0)
	await sm.save_to_slot(0)
	var tf := FileAccess.open(sm.slot_tmp_path(0), FileAccess.WRITE)
	if tf != null:
		tf.store_string("{}")
		tf.close()
	_check(FileAccess.file_exists(sm.slot_path(0)) and FileAccess.file_exists(sm.slot_backup_path(0)) and FileAccess.file_exists(sm.slot_tmp_path(0)),
		"G1 前置：主档 / .bak / .tmp 都在")
	_check(await _cloud_has("0"), "G2 前置：mock 云端有槽位 0")
	var cres: Dictionary = await sm.clear_slot(0)
	_check(not bool(cres.get("error", true)), "G3 clear_slot 返回成功")
	_check(bool(cres.get("cloud_deleted", false)), "G4 云端删除成功")
	_check(not FileAccess.file_exists(sm.slot_path(0)), "G5 本地主档已删")
	_check(not FileAccess.file_exists(sm.slot_backup_path(0)), "G6 本地 .bak 已删")
	_check(not FileAccess.file_exists(sm.slot_tmp_path(0)), "G7 本地 .tmp 已删")
	_check(not await _cloud_has("0"), "G8 mock 云端该槽位已删")
	_check(not bool(sm.get_slot_meta(0).get("exists", true)), "G9 槽位状态回到 exists=false")
	await sm.sync_from_server(true)
	_check(not bool(sm.get_slot_meta(0).get("exists", true)), "G10 sync_from_server 后槽位仍为空（不复活）")
	_check(not FileAccess.file_exists(sm.slot_path(0)), "G11 本地没被云端回填")
	_check(not await _cloud_has("0"), "G12 云端也没被再传回去")

	# ---------- H：离线删档 → 墓碑 → 联网 sync 补删云端（不复活） ----------
	await _mock_reset({})
	gm.current_scene_id = "scene_h"
	await sm.save_to_slot(0)
	_check(await _cloud_has("0"), "H1 前置：云端有档")
	api.is_online = false
	var hres: Dictionary = await sm.clear_slot(0)
	_check(not bool(hres.get("error", true)) and bool(hres.get("cloud_pending", false)),
		"H2 离线删档：本地已删、云端待补删", str(hres.get("message", "")))
	_check(not FileAccess.file_exists(sm.slot_path(0)), "H3 离线删档本地已清")
	_check(sm.is_pending_cloud_delete(0), "H4 已记下待补删墓碑")
	api.is_online = true
	await sm.sync_from_server(true)
	_check(not await _cloud_has("0"), "H5 联网 sync 补删云端（槽位不复活）")
	_check(not sm.is_pending_cloud_delete(0), "H6 补删成功后墓碑解除")
	_check(not bool(sm.get_slot_meta(0).get("exists", true)), "H7 槽位仍为空")

	# ---------- I：云端删除失败（500）→ 返回失败、本地不被误删、有反馈 ----------
	await _mock_reset({})
	gm.current_scene_id = "scene_i"
	await sm.save_to_slot(0)
	_warnings.clear()
	await _mock_fault({"delete": [500]})
	var ires: Dictionary = await sm.clear_slot(0)
	_check(bool(ires.get("error", false)), "I1 云端删除 500 → clear_slot 返回失败")
	_check(not bool(ires.get("local_deleted", true)), "I2 返回 local_deleted=false")
	_check(FileAccess.file_exists(sm.slot_path(0)), "I3 本地主档未被误删")
	_check(await _cloud_has("0"), "I4 云端仍有该档")
	_check(_warnings.size() >= 1, "I5 删除失败有可读反馈", str(_warnings))
	_check(not sm.is_pending_cloud_delete(0), "I6 失败不留下墓碑（避免误删后续新档）")

	# ---------- J：越权（两用户）+ 无身份 401 ----------
	await _mock_reset({"cloud": SLOT0_CLOUD})
	api.auth_token = "mock-token-b"
	api.guest_id = ""
	await sm.clear_slot(0)
	_check(await _cloud_has("0"), "J1 B 用户删不掉 A 用户的云端槽位")
	var st: Dictionary = await _state()
	var dels: Array = st.get("deletes", [])
	_check(dels.size() >= 1 and str(dels[-1].get("user", "")) == "mock_user_b" and bool(dels[-1].get("existed", true)) == false,
		"J2 删除以 B 身份发出且未命中 A 的档", str(dels[-1]) if dels.size() >= 1 else "no delete")
	api.auth_token = "mock-token-a"
	api.guest_id = "probe-guest-p2"
	var raw: Dictionary = await _http(HTTPClient.METHOD_DELETE, mock + "/api/saves/slot/0")
	_check(int(raw.get("code", 0)) == 401, "J3 无任何身份的 DELETE → 401", str(raw.get("code", 0)))
	var raw_guest: Dictionary = await _http(HTTPClient.METHOD_DELETE, mock + "/api/saves/slot/0", {}, PackedStringArray(["X-Guest-ID: probe-guest-p2"]))
	_check(int(raw_guest.get("code", 0)) == 404, "J4 仅游客身份 DELETE → 游客空间 404（不碰账号空间）", str(raw_guest.get("code", 0)))
	_check(await _cloud_has("0"), "J5 游客删除未动 A 的云端档")
	api.auth_token = ""
	api.guest_id = ""
	var before := await _count("DELETE", "/api/saves/slot/0")
	var nres: Dictionary = await api.delete_save_slot(0)
	_check(bool(nres.get("error", true)) and await _count("DELETE", "/api/saves/slot/0") == before,
		"J6 无身份时 APIManager 短路，不发删除请求")
	api.auth_token = "mock-token-a"
	api.guest_id = "probe-guest-p2"
	api.is_online = true

	# ================= 2. save_game() 调用方 await + 反馈 =================
	await _mock_reset({})
	api.max_retries = 0
	api.retry_delay_scale = 0.02
	api.pending_requests.clear()
	api._save_pending_queue()
	api._upload_retry_running = false
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.session_token = "mock-token-a"
	gm.current_case_id = "case_p2"
	gm.is_guest = false

	# ---------- K：badge_system._persist 失败可感知 + 防重入 ----------
	await _mock_fault({"upload": [500]})
	_failed_msgs.clear()
	_warnings.clear()
	sm.last_save_result = {}
	await badge._persist()
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_CLOUD_FAILED,
		"K1 徽章持久化 await 到了真实失败结果", str(sm.last_save_result.get("status", "")))
	_check(_failed_msgs.size() >= 1, "K2 徽章持久化失败发出 save_sync_failed（非静默）", str(_failed_msgs))
	_check(not badge._persisting, "K3 防重入标志已复位")

	await _mock_reset({})
	await _mock_fault({"upload": [500]})
	badge._persist()
	badge._persist()
	await create_timer(0.6).timeout
	_check(await _count("POST", "/api/saves") == 1, "K4 存档在飞时再次触发被防重入挡掉（只上传 1 次）",
		str(await _count("POST", "/api/saves")))
	_check(not badge._persisting, "K5 防重入标志最终复位")

	# ---------- L：game_manager._sync_cloud_save 失败可感知 ----------
	await _mock_reset({})
	await _mock_fault({"upload": [500]})
	_failed_msgs.clear()
	sm.last_save_result = {}
	gm.current_scene_id = "scene_l"
	await gm._sync_cloud_save()
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_CLOUD_FAILED,
		"L1 game_manager 同步后存档失败可感知", str(sm.last_save_result.get("status", "")))
	_check(_failed_msgs.size() >= 1, "L2 game_manager 存档失败有反馈（非静默）", str(_failed_msgs))
	_check(not gm._cloud_save_running, "L3 防重入标志已复位")

	# ---------- M：正常路径不回归 ----------
	await _mock_reset({})
	gm.current_scene_id = "scene_m"
	await gm._sync_cloud_save()
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_SYNCED, "M1 正常路径 game_manager 存档 synced",
		str(sm.last_save_result.get("status", "")))
	await badge._persist()
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_SYNCED, "M2 正常路径徽章持久化 synced",
		str(sm.last_save_result.get("status", "")))
	_check(await _uploads() >= 2, "M3 正常路径确有上传", str(await _uploads()))
	_check(api.get_pending_count() == 0, "M4 正常路径不残留队列项", str(api.get_pending_count()))

	# ================= 收尾：不留队列/墓碑/槽位，恢复默认参数 =================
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

	print("P2_RETRY_DELETE_RESULT pass=", _pass, " fail=", _fail)
	if _fail == 0:
		print("P2_RETRY_DELETE_OK")
	quit(0 if _fail == 0 else 1)
