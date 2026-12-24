extends SceneTree

## 探针：P2 容量预检 —— 写入前先看剩余空间（Web: navigator.storage.estimate，桌面: DirAccess.get_space_left），
## 不足就提前拒绝（可读提示「存储空间不足」+ 原档未动 + 零上传）；取不到剩余空间时退化为写入失败错误码识别。
## 全程指向 tools/mock_backend.py，不触真实后端、不写生产库。
##
## 用法：
##   python3 godot_project/tools/mock_backend.py 5399 &
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project --script res://tools/t_p2_capacity.gd

const T1 := 1766000100000

var mock := ""
var _pass := 0
var _fail := 0
var _cap_msgs: Array = []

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

func _mock_reset() -> void:
	await _http(HTTPClient.METHOD_POST, mock + "/mock/reset", {"server_now_ms": T1})

func _count(method: String, path: String) -> int:
	var st: Dictionary = await _state()
	var n := 0
	for e in (st.get("log", []) as Array):
		if str(e.get("method", "")) == method and str(e.get("path", "")) == path:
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

func _run() -> void:
	mock = OS.get_environment("MOCK_URL")
	if mock.is_empty():
		mock = "http://127.0.0.1:5399"
	var api = root.get_node_or_null("APIManager")
	var auth = root.get_node_or_null("AuthManager")
	var gm = root.get_node_or_null("GameManager")
	var sm = root.get_node_or_null("SaveManager")
	var settings = root.get_node_or_null("SettingsManager")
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
	api.guest_id = "probe-guest-cap"
	api.is_online = true
	api.max_retries = 0
	api.retry_delay_scale = 0.02
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_case_id = "case_cap"
	gm.current_scene_id = "scene_cap1"
	gm.current_slot = 0
	gm.is_guest = false
	sm.last_capacity_error = ""
	sm._capacity_free_override = -1
	for i in 3:
		sm.clear_slot_local(i)
		if sm.is_pending_cloud_delete(i):
			sm._mark_pending_cloud_delete(i, false)
	sm.save_capacity_insufficient.connect(func(msg): _cap_msgs.append(str(msg)))

	# ================= A. 正常容量 → 正常写 =================
	await _mock_reset()
	_check(sm.MAX_SAVE_BYTES == 512 * 1024, "A1 MAX_SAVE_BYTES = 512KB（单份上限）", str(sm.MAX_SAVE_BYTES))
	_check(sm.STORAGE_FREE_FACTOR == 2, "A2 STORAGE_FREE_FACTOR = 2（剩余至少是本次写入的 2 倍）", str(sm.STORAGE_FREE_FACTOR))
	var real_free: int = sm.available_storage_bytes()
	_check(real_free > 0, "A3 桌面真实剩余空间可读到（DirAccess.get_space_left）", str(real_free))
	_check(sm.check_storage_capacity(1024).get("ok", false), "A4 真实剩余充足 → 预检通过")
	var r: Dictionary = await sm.save_game()
	_check(str(r.get("status", "")) == sm.STATUS_SYNCED, "A5 正常容量下保存 synced", str(r.get("status", "")))
	_check(sm._is_readable_payload(sm._read_slot_json(sm.slot_path(0))), "A6 正常写出的档可读且校验和自洽")
	var before_text := _file_text(sm.slot_path(0))
	_check(before_text.length() > 0, "A7 原档已落盘（作为后面「原档未动」的基线）")

	# ================= B. 剩余不足 → 提前拒绝（注入剩余 1KB） =================
	_cap_msgs.clear()
	sm.last_capacity_error = ""
	sm._capacity_free_override = 1024
	var chk: Dictionary = sm.check_storage_capacity(4096)
	_check(chk.get("ok", true) == false, "B1 剩余 1KB / 需要 8KB → 预检拒绝", str(chk))
	_check(int(chk.get("free", -1)) == 1024 and int(chk.get("need", -1)) == 8192,
		"B2 预检回报 free=1024 need=8192（= 写入大小 × 2）", str(chk))
	var msg := str(chk.get("message", ""))
	_check(msg.find("存储空间不足") >= 0, "B3 提示文案说明「存储空间不足」", msg)
	_check(sm.last_capacity_error == msg, "B4 last_capacity_error 记录本次拒绝文案")
	_check(_cap_msgs.size() == 1 and str(_cap_msgs[0]) == msg, "B5 广播 save_capacity_insufficient 一次", str(_cap_msgs.size()))

	await _mock_reset()
	gm.current_scene_id = "scene_cap_blocked"
	var denied: Dictionary = await sm.save_to_slot(0)
	_check(str(denied.get("status", "")) == sm.STATUS_LOCAL_FAILED, "B6 容量不足 → status=local_failed", str(denied.get("status", "")))
	_check(denied.get("error", false) == true and denied.get("local_saved", true) == false,
		"B7 容量不足 error=true / local_saved=false", str(denied.get("error", "")))
	_check(str(denied.get("text", "")).find("存储空间不足") >= 0, "B8 返回文案对玩家说清「存储空间不足」", str(denied.get("text", "")))
	_check(denied.get("capacity", false) == true, "B9 结果带 capacity=true 标记（可与其他写失败区分）")
	_check(_file_text(sm.slot_path(0)) == before_text, "B10 原档未被改动（内容逐字节一致）")
	_check(str(sm._read_slot_json(sm.slot_path(0)).get("scene_id", "")) == "scene_cap1", "B11 原档 scene_id 仍是旧值")
	_check(await _count("POST", "/api/saves") == 0, "B12 容量不足零上传", str(await _count("POST", "/api/saves")))
	_check(api.pending_requests.size() == 0, "B13 容量不足不入离线队列", str(api.pending_requests.size()))

	# auto_save 同样不写
	settings.set_setting("auto_save_enabled", true)
	sm._last_auto_save_at = 0
	sm._last_auto_save_sig = ""
	var auto_res: Dictionary = await sm.auto_save("probe_cap")
	_check(str(auto_res.get("status", "")) == sm.STATUS_LOCAL_FAILED and _file_text(sm.slot_path(0)) == before_text,
		"B14 auto_save 同样被容量预检拒绝且原档未动", str(auto_res.get("status", "")))
	settings.set_setting("auto_save_enabled", false)

	# 切后台兜底写（web_flush_save）同样拒绝
	settings.set_setting("auto_save_enabled", true)
	sm._last_auto_save_at = 0
	sm._last_auto_save_sig = ""
	var flush_res: Dictionary = sm.web_flush_save("probe_cap")
	settings.set_setting("auto_save_enabled", false)
	_check(str(flush_res.get("status", "")) == sm.STATUS_LOCAL_FAILED
		and str(flush_res.get("text", "")).find("存储空间不足") >= 0
		and _file_text(sm.slot_path(0)) == before_text,
		"B15 web_flush_save 拒绝且文案可读、原档未动", str(flush_res.get("status", "")))

	# 底层写盘接口也拦（剩余压到 64 字节，连最小的档也放不下）
	sm._capacity_free_override = 64
	var w: Dictionary = sm._write_slot_file(0, {"case_id": "case_cap", "scene_id": "scene_direct", "slot": 0, "timestamp": 1}, false)
	_check(w.get("error", false) == true and w.get("capacity", false) == true and _file_text(sm.slot_path(0)) == before_text,
		"B16 _write_slot_file 底层也拒绝（capacity=true）", str(w.get("message", "")))

	# ================= C. 阈值边界 / 取不到剩余空间 / 错误码兜底 =================
	sm._capacity_free_override = 2048
	_check(sm.check_storage_capacity(1024).get("ok", false), "C1 剩余正好 = 写入 × 2 → 放行")
	sm._capacity_free_override = 2047
	_check(sm.check_storage_capacity(1024).get("ok", true) == false, "C2 剩余差 1 字节（2047 < 2048）→ 拒绝")
	sm._capacity_free_override = -2
	_check(sm.available_storage_bytes() == -1, "C3 强制「取不到剩余空间」→ available = -1")
	_check(sm.check_storage_capacity(10 * 1024 * 1024).get("ok", false), "C4 取不到剩余空间 → 不预检拒绝（不误拦）")
	gm.current_scene_id = "scene_cap_unknown"
	var r2: Dictionary = await sm.save_to_slot(0)
	_check(str(r2.get("status", "")) == sm.STATUS_SYNCED, "C5 取不到剩余空间时保存照常成功", str(r2.get("status", "")))
	before_text = _file_text(sm.slot_path(0))

	var e1: Dictionary = sm._write_error_as_capacity(ERR_FILE_CANT_WRITE)
	_check(e1.get("capacity", false) == true and str(e1.get("message", "")).find("存储空间不足") >= 0,
		"C6 写失败错误码 ERR_FILE_CANT_WRITE → 识别为存储空间不足", str(e1.get("message", "")))
	_check(str(e1.get("message", "")).find("已保留原存档") >= 0, "C7 错误码文案说明原存档已保留")
	_check(sm._write_error_as_capacity(ERR_OUT_OF_MEMORY).get("capacity", false) == true, "C8 ERR_OUT_OF_MEMORY 也识别为空间不足")
	_check(sm._write_error_as_capacity(ERR_FILE_CANT_OPEN).is_empty(), "C9 其它错误码（如打不开）不误判为容量问题")
	_check(sm._write_error_as_capacity(ERR_CANT_CREATE).is_empty(), "C10 ERR_CANT_CREATE 不误判为容量问题")

	# ================= D. 与单份大小上限的衔接 =================
	sm._capacity_free_override = 1024 * 1024 * 1024   # 剩余 1GB，充足
	sm.last_capacity_error = ""
	_cap_msgs.clear()
	gm.scene_state = {"phase": 0, "clue_ids": [], "big": "x".repeat(600 * 1024)}
	var too_big: Dictionary = await sm.save_to_slot(0)
	_check(str(too_big.get("status", "")) == sm.STATUS_LOCAL_FAILED
		and str(too_big.get("message", "")).find("过大") >= 0,
		"D1 剩余充足但单份超 512KB → 仍按「存档内容过大」拒绝", str(too_big.get("message", "")))
	_check(too_big.get("capacity", false) == false, "D2 大小上限失败不标 capacity（两类拒绝互不混淆）")
	_check(sm.last_capacity_error == "" and _cap_msgs.is_empty(), "D3 大小上限失败不写容量错误状态/不广播容量信号")
	_check(_file_text(sm.slot_path(0)) == before_text, "D4 超限时原档未动")
	gm.scene_state = {}
	gm.current_scene_id = "scene_cap_after_big"
	var r3: Dictionary = await sm.save_to_slot(0)
	_check(str(r3.get("status", "")) == sm.STATUS_SYNCED, "D5 恢复正常大小后保存成功", str(r3.get("status", "")))

	# ================= E. 恢复真实探测 =================
	sm._capacity_free_override = -1
	gm.current_scene_id = "scene_cap_final"
	var r4: Dictionary = await sm.save_to_slot(0)
	var final_main: Dictionary = sm._read_slot_json(sm.slot_path(0))
	_check(str(r4.get("status", "")) == sm.STATUS_SYNCED, "E1 恢复真实探测后保存 synced", str(r4.get("status", "")))
	_check(sm.verify_payload_checksum(final_main) and str(final_main.get("scene_id", "")) == "scene_cap_final",
		"E2 最终档内容正确且校验和自洽")
	_check(await _count("POST", "/api/saves") == 3, "E3 被拒的保存零上传，只有 3 次成功保存上传了（C5/D5/E1）",
		str(await _count("POST", "/api/saves")))

	for i in 3:
		sm.clear_slot_local(i)
	print("")
	print("P2_CAPACITY_RESULT pass=%d fail=%d" % [_pass, _fail])
	if _fail == 0:
		print("P2_CAPACITY_OK")
	quit(0 if _fail == 0 else 1)
