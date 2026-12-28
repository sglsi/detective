extends SceneTree

## 探针：P2 剩余项（12-25 只读复查清单剩余部分）
##   A1 _sync_body 写盘失败不计 synced / A2 读档未落盘不静默 / A3 服务端时间写回失败不宣称同步
##   B1 上传前 512KB 预检 / B2 update_case_progress 游客门禁
##   C1 clear_slot_local 标签页闸门（游客仍可用）/ C2 web_flush_save 墓碑跳过 + 估算刷新
##   D1 登出清旧身份离线队列与墓碑 / E1 墓碑补删回执 / F1 诊断导出走校验和 + .bak / G1 时间回写不覆盖 .bak
## 全程指向 tools/mock_backend.py，不触真实后端、不写生产库。
##
## 用法：
##   python3 godot_project/tools/mock_backend.py 5399 &
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project --script res://tools/t_p2_rest_fixes.gd

const T1 := 1766000100000

var mock := ""
var _pass := 0
var _fail := 0
var _sync_failed_msgs: Array = []
var _notices: Array = []
var _delete_signals: Array = []
var _req_actions: Array = []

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
	http.timeout = 8.0
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	var payload := ""
	if not body.is_empty():
		payload = JSON.stringify(body)
	var err := http.request(url, headers, method, payload)
	if err != OK:
		http.queue_free()
		return {"error": true, "message": "request err " + str(err)}
	var r = await http.request_completed
	http.queue_free()
	var code := int(r[1])
	var text: String = (r[3] as PackedByteArray).get_string_from_utf8()
	var parsed = JSON.parse_string(text)
	return {"code": code, "data": parsed if parsed is Dictionary else {}, "raw": text}

func _state() -> Dictionary:
	var st: Dictionary = await _http(HTTPClient.METHOD_GET, mock + "/mock/state")
	return st.get("data", {}) as Dictionary

func _mock_reset(body: Dictionary = {}) -> void:
	var b := body.duplicate(true)
	if not b.has("server_now_ms"):
		b["server_now_ms"] = T1
	await _http(HTTPClient.METHOD_POST, mock + "/mock/reset", b)

func _count_prefix(method: String, prefix: String) -> int:
	var st: Dictionary = await _state()
	var n := 0
	for e in (st.get("log", []) as Array):
		if str(e.get("method", "")) == method and str(e.get("path", "")).begins_with(prefix):
			n += 1
	return n

func _file_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var t := f.get_as_text()
	f.close()
	return t

func _cloud_payload(case_id: String, ts: int, updated_at: String) -> Dictionary:
	return {"case_id": case_id, "scene_id": "scene_cloud", "timestamp": ts,
		"save_version": 1, "updated_at": updated_at}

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
	api.guest_id = "probe-rest-guest"
	api.is_online = true
	api.max_retries = 0
	api.retry_delay_scale = 0.02
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_case_id = "case_rest"
	gm.current_scene_id = "scene_rest1"
	gm.current_slot = 0
	gm.is_guest = false
	sm._capacity_free_override = -1
	sm._tab_lock_state_override = ""
	sm._fault_inject = ""
	sm.clear_pending_cloud_deletes()
	for i in 3:
		sm.clear_slot_local(i)
	sm.save_sync_failed.connect(func(msg): _sync_failed_msgs.append(str(msg)))
	sm.cloud_delete_completed.connect(func(slot): _delete_signals.append(int(slot)))
	api.request_completed.connect(func(action, _ok, _resp): _req_actions.append(str(action)))
	if ui_bus:
		ui_bus.connect("show_notification", func(msg, _dur = 3.0): _notices.append(str(msg)))

	# ================= G1: .bak 语义（时间回写不覆盖 .bak） =================
	print("=== G1 .bak 语义 ===")
	await _mock_reset()
	var r1: Dictionary = await sm.save_game()
	_check(str(r1.get("status", "")) == sm.STATUS_SYNCED, "G1-1 首次保存 synced", str(r1.get("status", "")))
	_check(not FileAccess.file_exists(sm.slot_backup_path(0)), "G1-2 首次保存无旧档 → 无 .bak")
	gm.current_scene_id = "scene_rest2"
	var r2: Dictionary = await sm.save_game()
	_check(str(r2.get("status", "")) == sm.STATUS_SYNCED, "G1-3 第二次保存 synced", str(r2.get("status", "")))
	var bak_before := _file_text(sm.slot_backup_path(0))
	_check(bak_before.find("scene_rest1") >= 0, "G1-4 .bak 保存上一份（scene_rest1）")
	var stamp_res: Dictionary = sm._stamp_server_time(0, "2026-07-01T00:00:00.000Z")
	_check(not stamp_res.get("error", true), "G1-5 _stamp_server_time 返回成功", str(stamp_res))
	_check(_file_text(sm.slot_backup_path(0)) == bak_before, "G1-6 时间戳回写不覆盖 .bak（仍为上一份）")
	var main_after: Dictionary = sm._read_slot_json(sm.slot_path(0))
	_check(str(main_after.get("server_updated_at", "")) == "2026-07-01T00:00:00.000Z", "G1-7 主档 server_updated_at 已更新")
	_check(str(main_after.get("scene_id", "")) == "scene_rest2", "G1-8 主档内容仍为最新进度")
	gm.current_scene_id = "scene_rest3"
	await sm.save_game()
	_check(_file_text(sm.slot_backup_path(0)).find("scene_rest2") >= 0, "G1-9 普通写入口仍转存 .bak")

	# ================= A3: 服务端时间写回失败不宣称同步 =================
	print("=== A3 服务端时间写回 ===")
	var r_missing: Dictionary = sm._stamp_server_time(2, "2026-07-01T00:00:00.000Z")
	_check(r_missing.get("error", false), "A3-1 本地槽位不存在时 _stamp_server_time 返回 error")
	_check(str(r_missing.get("message", "")).find("不存在") >= 0, "A3-2 带可读失败原因", str(r_missing.get("message", "")))
	sm._capacity_free_override = 0
	var main_before := _file_text(sm.slot_path(0))
	var r_cap: Dictionary = sm._stamp_server_time(0, "2026-08-01T00:00:00.000Z")
	_check(r_cap.get("error", false), "A3-3 写盘失败（容量不足）→ 返回 error")
	_check(str(r_cap.get("message", "")).find("服务端时间写回本地失败") >= 0, "A3-4 失败原因说明是服务端时间写回失败")
	_check(_file_text(sm.slot_path(0)) == main_before, "A3-5 写失败时本地主档未被改动（不假装已同步）")
	sm.last_save_result = {"slot": 0, "status": sm.STATUS_QUEUED, "queued": true,
		"save_id": "local_queued", "text": "已保存到本机，联网后自动同步"}
	var local_ts := float(sm._read_slot_json(sm.slot_path(0)).get("timestamp", 0.0))
	await sm._on_upload_retry_succeeded(0, "2026-08-01T00:00:00.000Z", local_ts)
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_QUEUED,
		"A3-6 时间写回失败时补传回调不把 queued 翻成 synced", str(sm.last_save_result.get("status", "")))
	sm._capacity_free_override = -1
	await sm._on_upload_retry_succeeded(0, "2026-08-01T00:00:00.000Z", local_ts)
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_SYNCED,
		"A3-7 恢复正常后补传回调把 queued 翻成 synced（既有路径不回归）", str(sm.last_save_result.get("status", "")))

	# ================= A1: _sync_body 写失败不计 synced =================
	print("=== A1 _sync_body 写失败计数 ===")
	await _mock_reset({"cloud": {"1": _cloud_payload("case_cloud1", 1766000000, "2026-05-01T00:00:00.000Z")}})
	sm.clear_slot_local(1)
	sm._last_sync_time = 0
	sm._capacity_free_override = 0
	var sres: Dictionary = await sm.sync_from_server(true)
	_check(int(sres.get("synced", -1)) == 0, "A1-1 写盘失败不计 synced", str(sres))
	_check(int(sres.get("failed", -1)) >= 1, "A1-2 写盘失败计入 failed", str(sres))
	_check(not bool(sm.get_slot_meta(1).get("exists", false)), "A1-3 失败槽位未被标成已同步（本地仍无档）")
	sm._capacity_free_override = -1
	sm._last_sync_time = 0
	var sres2: Dictionary = await sm.sync_from_server(true)
	_check(int(sres2.get("synced", -1)) == 1 and int(sres2.get("failed", 0)) == 0,
		"A1-4 恢复容量后正常同步计 synced=1 failed=0", str(sres2))
	_check(bool(sm.get_slot_meta(1).get("exists", false)), "A1-5 恢复后槽位已落盘")

	# ================= A2: 读档未落盘不静默 =================
	print("=== A2 读档未落盘 ===")
	await _mock_reset({"cloud": {"1": _cloud_payload("case_cloud1", 1766000000, "2026-05-01T00:00:00.000Z")}})
	sm.clear_slot_local(1)
	sm._capacity_free_override = 0
	sm.last_restore_persisted = true
	var ok1: bool = await sm.load_slot(1)
	_check(ok1, "A2-1 写盘失败时仍载入内存（返回 true）")
	_check(not sm.last_restore_persisted, "A2-2 last_restore_persisted=false（已载入内存但未落盘）")
	_check(str(sm.last_restore_warning).find("未落盘") >= 0, "A2-3 last_restore_warning 给出未落盘原因", sm.last_restore_warning)
	_check(str(gm.current_case_id) == "case_cloud1", "A2-4 内存态已是云端档", str(gm.current_case_id))
	sm._capacity_free_override = -1
	sm.clear_slot_local(1)
	sm._tab_lock_state_override = "unavailable"
	sm.last_restore_persisted = true
	var ok2: bool = await sm.load_slot(1)
	_check(ok2, "A2-5 只读标签页仍可读（不落盘但可读）")
	_check(not sm.last_restore_persisted, "A2-6 只读标签页 last_restore_persisted=false")
	_check(str(sm.last_restore_warning).find("只读标签页") >= 0, "A2-7 只读标签页未落盘原因标明", sm.last_restore_warning)
	_check(not FileAccess.file_exists(sm.slot_path(1)), "A2-8 只读标签页未写盘")
	sm._tab_lock_state_override = ""

	await _mock_reset()
	gm.current_case_id = "case_rest"
	gm.current_scene_id = "scene_bak1"
	gm.current_slot = 0
	sm.clear_slot_local(0)
	await sm.save_game()
	gm.current_scene_id = "scene_bak2"
	await sm.save_game()
	var wf := FileAccess.open(sm.slot_path(0), FileAccess.WRITE)
	wf.store_string("{broken json")
	wf.close()
	sm._capacity_free_override = 0
	sm.last_restore_persisted = true
	var ok3: bool = await sm.load_slot(0)
	_check(ok3, "A2-9 主档损坏时从 .bak 恢复成功")
	_check(str(gm.current_scene_id) == "scene_bak1", "A2-10 恢复内容是 .bak 那份", str(gm.current_scene_id))
	_check(not sm.last_restore_persisted, "A2-11 回退后的自愈写盘失败不静默（last_restore_persisted=false）")
	_check(str(sm.last_restore_warning).find("未落盘") >= 0, "A2-12 给出未落盘原因", sm.last_restore_warning)
	sm._capacity_free_override = -1

	# ================= B1: 上传前 512KB 预检 =================
	print("=== B1 上传前大小预检 ===")
	gm.current_scene_id = "scene_big"
	sm.clear_slot_local(0)
	await sm.save_game()
	await _mock_reset()
	var big: Dictionary = sm._read_slot_json(sm.slot_path(0)).duplicate(true)
	big["slot"] = 2
	big["case_id"] = "case_big"
	big["blob"] = "x".repeat(600 * 1024)
	sm.seal_payload(big)
	sm.clear_slot_local(2)
	var bf := FileAccess.open(sm.slot_path(2), FileAccess.WRITE)
	bf.store_string(JSON.stringify(big, "\t"))
	bf.close()
	_sync_failed_msgs.clear()
	var ok_up: bool = await sm._upload_local_slot(2)
	_check(not ok_up, "B1-1 超限存档不上传（返回 false）")
	var big_msg := ""
	for m in _sync_failed_msgs:
		if str(m).find("存档过大") >= 0:
			big_msg = str(m)
	_check(big_msg != "", "B1-2 给出「存档过大」明确错误", str(_sync_failed_msgs))
	var st1: Dictionary = await _state()
	_check((st1.get("uploads", []) as Array).is_empty(), "B1-3 零上传请求（未发 POST /api/saves）")
	_check(api.get_pending_count() == 0, "B1-4 不入离线队列")
	sm.clear_slot_local(2)

	# ================= B2: update_case_progress 游客门禁 =================
	print("=== B2 进度上报游客门禁 ===")
	await _mock_reset()
	auth.current_auth_state = auth.AuthState.GUEST
	gm.is_guest = true
	api.pending_requests.clear()
	_req_actions.clear()
	await sm.update_case_progress("case_rest", {"status": "in_progress"})
	_check(await _count_prefix("POST", "/api/progress") == 0 and not _req_actions.has("update_progress"),
		"B2-1 游客直调 update_case_progress 不发请求", str(_req_actions))
	_check(api.pending_requests.is_empty(), "B2-2 游客也不入离线队列")
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	gm.is_guest = false
	_req_actions.clear()
	await sm.update_case_progress("case_rest", {"status": "in_progress"})
	var upd_n := 0
	for a in _req_actions:
		if str(a) == "update_progress":
			upd_n += 1
	_check(upd_n == 1, "B2-3 登录态正常上报 /api/progress（PUT /api/progress/<case>）", str(_req_actions))

	# ================= C1: clear_slot_local 闸门 =================
	print("=== C1 clear_slot_local 闸门 ===")
	await _mock_reset()
	gm.current_case_id = "case_rest"
	gm.current_scene_id = "scene_c1"
	gm.current_slot = 0
	sm.clear_slot_local(0)
	await sm.save_game()
	sm._tab_lock_state_override = "unavailable"
	var n_blocked: int = sm.clear_slot_local(0)
	_check(n_blocked == 0, "C1-1 只读标签页 clear_slot_local 不删文件（返回 0）", str(n_blocked))
	_check(FileAccess.file_exists(sm.slot_path(0)), "C1-2 只读标签页文件仍在")
	sm._tab_lock_state_override = ""
	auth.current_auth_state = auth.AuthState.GUEST
	var gp: String = sm.slot_path(0)
	DirAccess.make_dir_recursive_absolute("user://" + sm._user_save_subdir())
	var gf := FileAccess.open(gp, FileAccess.WRITE)
	gf.store_string("{}")
	gf.close()
	_check(FileAccess.file_exists(gp), "C1-3 游客命名空间下已建本地临时档")
	var n_guest: int = sm.clear_slot_local(0)
	_check(n_guest >= 1 and not FileAccess.file_exists(gp), "C1-4 游客 clear_slot_local 仍可用（不设游客门禁）", str(n_guest))
	auth.current_auth_state = auth.AuthState.LOGGED_IN

	# ================= C2: web_flush_save 墓碑跳过 + 估算刷新 =================
	print("=== C2 web_flush_save ===")
	await _mock_reset()
	gm.current_case_id = "case_rest"
	gm.current_scene_id = "scene_c2"
	gm.current_slot = 0
	sm.clear_slot_local(0)
	settings.set_setting("auto_save_enabled", true)
	sm._mark_pending_cloud_delete(0, true)
	var fr: Dictionary = sm.web_flush_save("probe")
	_check(bool(fr.get("skipped", false)) and str(fr.get("reason", "")) == "pending_delete",
		"C2-1 墓碑槽位 web_flush_save 跳过", str(fr))
	_check(not FileAccess.file_exists(sm.slot_path(0)), "C2-2 墓碑槽位不落盘（不复活已删档）")
	sm._mark_pending_cloud_delete(0, false)
	sm._capacity_free_override = -2
	var fr2: Dictionary = sm.web_flush_save("probe")
	_check(not bool(fr2.get("skipped", false)), "C2-3 估算取不到时不因旧缓存误拒（尝试写盘）", str(fr2))
	_check(FileAccess.file_exists(sm.slot_path(0)), "C2-4 本地已落盘")
	sm._capacity_free_override = -1
	settings.set_setting("auto_save_enabled", false)

	# ================= D1: 登出清离线队列与墓碑 =================
	print("=== D1 登出清队列/墓碑 ===")
	await _mock_reset()
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": "mock_user_a", "username": "mockA", "email": "mock@example.com"}
	api.auth_token = "mock-token-a"
	api.guest_id = "probe-rest-guest"
	gm.current_case_id = "case_rest"
	gm.current_scene_id = "scene_d1"
	gm.current_slot = 0
	sm.clear_slot_local(0)
	await sm.save_game()
	var d1_slot_path: String = sm.slot_path(0)
	api.pending_requests.clear()
	api._queue_request("upload_save", {"case_id": "case_rest", "slot": 0, "timestamp": 1766000000})
	api._queue_request("update_progress", {"case_id": "case_rest", "progress": {"x": 1}})
	api._queue_request("other_probe_type", {"keep": true})
	sm._mark_pending_cloud_delete(1, true)
	auth.logout()
	_check(api.pending_requests.size() == 1 and str(api.pending_requests[0].get("type", "")) == "other_probe_type",
		"D1-1 登出丢弃 upload_save/update_progress（其他类型保留）", str(api.pending_requests))
	_check(api._pending_upload_slots().is_empty(), "D1-2 登出后无待补传上传项")
	_check(not sm.is_pending_cloud_delete(1), "D1-3 登出清掉待补删墓碑")
	_check(not FileAccess.file_exists("user://pending_slot_deletes.json"), "D1-4 墓碑持久化文件已删")
	_check(_file_text(api.PENDING_QUEUE_PATH).find("upload_save") < 0, "D1-5 落盘队列文件不含旧写入项")
	_check(FileAccess.file_exists(d1_slot_path), "D1-6 登出保留本地存档文件")
	api.pending_requests.clear()
	api._save_pending_queue()
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": "mock_user_a", "username": "mockA", "email": "mock@example.com"}
	api.auth_token = "mock-token-a"
	gm.is_guest = false
	gm.current_case_id = "case_rest"

	# ================= E1: 墓碑补删回执 =================
	print("=== E1 补删回执 ===")
	await _mock_reset({"cloud": {"1": _cloud_payload("case_del1", 1766000000, "2026-05-02T00:00:00.000Z")}})
	sm._mark_pending_cloud_delete(1, true)
	_delete_signals.clear()
	_notices.clear()
	await sm._flush_pending_cloud_deletes()
	_check(_delete_signals == [1], "E1-1 补删成功发 cloud_delete_completed(slot)", str(_delete_signals))
	_check(not sm.is_pending_cloud_delete(1), "E1-2 墓碑已解除")
	var st2: Dictionary = await _state()
	_check(not (st2.get("cloud", {}) as Dictionary).has("1"), "E1-3 云端槽位已删")
	var notice_ok := false
	for n in _notices:
		if str(n).find("离线删除的存档已在云端删除") >= 0:
			notice_ok = true
	_check(notice_ok, "E1-4 玩家可见轻提示", str(_notices))

	# ================= F1: 诊断导出只读 helper =================
	print("=== F1 诊断导出 ===")
	await _mock_reset()
	gm.current_case_id = "case_rest"
	gm.current_scene_id = "scene_f1a"
	gm.current_slot = 0
	sm.clear_slot_local(0)
	await sm.save_game()
	var d1: Dictionary = sm.read_slot_for_diagnostic(0)
	_check(str(d1.get("scene_id", "")) == "scene_f1a", "F1-1 主档有效时返回主档内容", str(d1.get("scene_id", "")))
	gm.current_scene_id = "scene_f1b"
	await sm.save_game()
	var wf1 := FileAccess.open(sm.slot_path(0), FileAccess.WRITE)
	wf1.store_string("{bad json")
	wf1.close()
	var d2: Dictionary = sm.read_slot_for_diagnostic(0)
	_check(str(d2.get("scene_id", "")) == "scene_f1a", "F1-2 主档损坏时回退 .bak（不导出坏内容）", str(d2.get("scene_id", "")))
	var tampered: Dictionary = sm._read_slot_json(sm.slot_backup_path(0)).duplicate(true)
	tampered["scene_id"] = "scene_tampered"
	var wf2 := FileAccess.open(sm.slot_path(0), FileAccess.WRITE)
	wf2.store_string(JSON.stringify(tampered))
	wf2.close()
	var d3: Dictionary = sm.read_slot_for_diagnostic(0)
	_check(str(d3.get("scene_id", "")) == "scene_f1a", "F1-3 主档校验和不符时回退 .bak", str(d3.get("scene_id", "")))
	sm.clear_slot_local(0)
	_check(sm.read_slot_for_diagnostic(0).is_empty(), "F1-4 主档与备份都不可用 → 返回空（导出失败）")
	_check(sm.read_slot_for_diagnostic(99).is_empty(), "F1-5 非法槽位返回空")
	var rw := _file_text("res://scripts/clue/reasoning_wall.gd")
	var sp := _file_text("res://scripts/ui/side_panel.gd")
	_check(rw.find("read_slot_for_diagnostic") >= 0 and sp.find("read_slot_for_diagnostic") >= 0,
		"F1-6 推理墙/侧边栏诊断导出改走只读 helper")
	_check(rw.find("SaveManager.slot_path(") < 0 and sp.find("SaveManager.slot_path(") < 0,
		"F1-7 两处不再直读主档路径")

	# ================= 收尾清理 =================
	sm.clear_pending_cloud_deletes()
	for i in 3:
		sm.clear_slot_local(i)
	sm._capacity_free_override = -1
	sm._tab_lock_state_override = ""
	api.pending_requests.clear()
	api._save_pending_queue()
	api.auth_token = ""
	api.guest_id = ""
	api.is_online = false
	api.base_url = "http://127.0.0.1:1"
	print("P2_REST_FIXES_RESULT pass=", _pass, " fail=", _fail)
	print("P2_REST_FIXES_" + ("OK" if _fail == 0 else "FAILED"))
	quit(0 if _fail == 0 else 1)
