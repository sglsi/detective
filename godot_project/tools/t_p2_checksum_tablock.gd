extends SceneTree

## 探针：P2 三项 —— ① 跨标签页独占锁（本页被占时全面只读）② 存档校验和 + 512KB 大小上限
## 全程指向 tools/mock_backend.py，不触真实后端、不写生产库。
##
## 用法：
##   python3 godot_project/tools/mock_backend.py 5399 &
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project \
##     --script res://tools/t_p2_checksum_tablock.gd

const T1 := 1766000100000

var mock := ""
var _pass := 0
var _fail := 0
var _warnings: Array = []
var _checksum_fails: Array = []
var _tab_blocks: int = 0
var _recovered: Array = []
var _no_save: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("[PASS] ", label, ("  " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("[FAIL] ", label, ("  " + detail) if detail != "" else "")

func _http(method: int, url: String, body: Dictionary = {}, raw_body: String = "") -> Dictionary:
	var http := HTTPRequest.new()
	root.add_child(http)
	http.timeout = 8.0
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	var payload := raw_body
	if payload.is_empty() and not body.is_empty():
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
	var b := {"server_now_ms": T1}
	for k in body:
		b[k] = body[k]
	await _http(HTTPClient.METHOD_POST, mock + "/mock/reset", b)

func _count(method: String, path: String) -> int:
	var st: Dictionary = await _state()
	var n := 0
	for e in (st.get("log", []) as Array):
		if str(e.get("method", "")) == method and str(e.get("path", "")) == path:
			n += 1
	return n

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	return d if d is Dictionary else {}

func _write_raw(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.flush()
	f.close()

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
	api.guest_id = "probe-guest-ck"
	api.is_online = true
	api.max_retries = 0
	api.retry_delay_scale = 0.02
	api.retry_attempts_done = 0
	api._upload_retry_running = false
	api.pending_requests.clear()
	api._save_pending_queue()
	gm.current_case_id = "case_ck"
	gm.current_scene_id = "scene_ck1"
	gm.current_slot = 0
	gm.is_guest = false
	sm.last_save_result = {}
	sm.last_backup_restore_message = ""
	sm.last_checksum_error = ""
	sm.last_tab_block_message = ""
	sm._tab_lock_state_override = ""
	for i in 3:
		sm.clear_slot_local(i)
		if sm.is_pending_cloud_delete(i):
			sm._mark_pending_cloud_delete(i, false)

	sm.save_checksum_failed.connect(func(slot, msg): _checksum_fails.append(str(msg)))
	sm.save_blocked_by_tab.connect(func(): _tab_blocks += 1)
	sm.slot_recovered_from_backup.connect(func(slot): _recovered.append(slot))
	sm.no_save_found.connect(func(): _no_save += 1)
	if ui_bus != null:
		ui_bus.show_warning.connect(func(msg, _d): _warnings.append(str(msg)))

	# ================= A. 本地档写入带 checksum =================
	await _mock_reset()
	var r: Dictionary = await sm.save_game()
	_check(str(r.get("status", "")) == sm.STATUS_SYNCED, "A1 正常保存 synced", str(r.get("status", "")))
	var main := _read_json(sm.slot_path(0))
	var ck := str(main.get("checksum", ""))
	_check(ck.length() == 64, "A2 本地档带 64 位 checksum", str(ck.length()))
	_check(sm.verify_payload_checksum(main), "A3 写出的档校验和自洽")
	_check(sm._is_readable_payload(main), "A4 写出的档判为可读")
	_check(ck == sm.compute_checksum(main), "A5 checksum 与内容重算一致")

	# JSON 文本往返 + 模拟云端 jsonb（key 乱序 / int 变 float）后校验和仍一致
	var reordered := {}
	var keys: Array = main.keys()
	keys.reverse()
	for k in keys:
		var v = main[k]
		if v is int:
			v = float(v)
		reordered[k] = v
	_check(sm.verify_payload_checksum(reordered), "A6 key 乱序 + int→float（jsonb 往返）校验仍通过")

	# ================= B. 篡改检测 → 回退 .bak =================
	gm.current_scene_id = "scene_ck2"
	r = await sm.save_game()
	_check(str(r.get("status", "")) == sm.STATUS_SYNCED, "B1 第二次保存 synced", str(r.get("status", "")))
	var bak := _read_json(sm.slot_backup_path(0))
	_check(not bak.is_empty() and sm.verify_payload_checksum(bak), "B2 .bak 存在且校验和自洽", str(bak.get("scene_id", "")))
	main = _read_json(sm.slot_path(0))
	_check(str(main.get("scene_id", "")) == "scene_ck2", "B3 主档是新版 scene_ck2")
	# 构造一份「上一版」备份（synced 保存后 _stamp_server_time 会把主档再写一遍，
	# .bak 与主档同内容；这里显式放一份旧版，验证回退拿到的是备份而不是坏主档）
	var prev := main.duplicate(true)
	prev["scene_id"] = "scene_ck1"
	sm.seal_payload(prev)
	_write_raw(sm.slot_backup_path(0), JSON.stringify(prev, "\t"))

	# 篡改主档一个字段（checksum 保持原值）
	main["scene_id"] = "scene_tampered"
	_write_raw(sm.slot_path(0), JSON.stringify(main, "\t"))
	var tampered := _read_json(sm.slot_path(0))
	_check(str(tampered.get("case_id", "")) == "case_ck", "B4 篡改后的档仍能解析且 case_id 非空（只坏在内容）")
	_check(not sm.verify_payload_checksum(tampered), "B5 篡改一字段 → 校验和不符被识别")
	_check(not sm._is_readable_payload(tampered), "B6 篡改档判为不可读（视为损坏）")
	_check(not sm.get_slot_meta(0).get("exists", false) or str(sm.get_slot_meta(0).get("scene_id", "")) == "scene_ck1",
		"B7 列表/摘要不会展示被篡改的内容", str(sm.get_slot_meta(0).get("scene_id", "")))
	_recovered.clear()
	var loaded: bool = await sm.load_slot(0)
	_check(loaded, "B8 主档损坏仍能读档成功（走 .bak 回退）")
	_check(str(gm.current_scene_id) == "scene_ck1", "B9 读到的是 .bak 里的旧数据 scene_ck1", str(gm.current_scene_id))
	_check(_recovered.size() == 1, "B10 广播 slot_recovered_from_backup", str(_recovered))
	_check(sm.last_backup_restore_message != "", "B11 给出「已从备份恢复」提示", sm.last_backup_restore_message)
	var healed := _read_json(sm.slot_path(0))
	_check(sm.verify_payload_checksum(healed) and str(healed.get("scene_id", "")) == "scene_ck1",
		"B12 主档已用备份内容自愈且校验和正确")
	_check(sm.verify_payload_checksum(_read_json(sm.slot_backup_path(0))), "B13 .bak 未被损坏主档覆盖")

	# ================= C. 老档（无 checksum）向后兼容 =================
	sm.clear_slot_local(0)
	var legacy := {
		"save_version": sm.CURRENT_SAVE_VERSION, "timestamp": 1766000000.0, "server_updated_at": "",
		"local_dirty": false, "case_id": "case_legacy", "scene_id": "scene_legacy", "slot": 0,
		"scene_state": {"phase": 0, "clue_ids": []}, "difficulty": 1,
	}
	_write_raw(sm.slot_path(0), JSON.stringify(legacy, "\t"))
	var legacy_raw := _read_json(sm.slot_path(0))
	_check(not legacy_raw.has("checksum"), "C1 老档确实没有 checksum 字段")
	_check(sm.verify_payload_checksum(legacy_raw), "C2 无 checksum 老档视为「无校验」放行")
	_check(sm.get_slot_meta(0).get("exists", false), "C3 老档在列表里可见")
	loaded = await sm.load_slot(0)
	_check(loaded, "C4 老档能正常读档")
	_check(str(gm.current_scene_id) == "scene_legacy", "C5 老档内容正确恢复", str(gm.current_scene_id))
	var backfilled := _read_json(sm.slot_path(0))
	_check(str(backfilled.get("checksum", "")).length() == 64, "C6 读档后补算 checksum 并写回")
	_check(sm.verify_payload_checksum(backfilled) and str(backfilled.get("scene_id", "")) == "scene_legacy",
		"C7 补写后的档校验和自洽且内容未坏")
	var before_text := JSON.stringify(backfilled, "\t")
	loaded = await sm.load_slot(0)
	var after := _read_json(sm.slot_path(0))
	_check(loaded and JSON.stringify(after, "\t") == before_text, "C8 再次读档不改写已补全的档（稳定）")

	# ================= D. 无 .bak 且被篡改 → 明确失败，不返回坏数据 =================
	# 清空云端：本段只验证「本地坏档 + 无备份」的判定，不能让云端回退把 D 变成读档成功
	await _mock_reset()
	sm.clear_slot_local(0)
	var broken := legacy.duplicate(true)
	broken["scene_id"] = "scene_broken"
	broken["checksum"] = "0".repeat(64)
	_write_raw(sm.slot_path(0), JSON.stringify(broken, "\t"))
	_no_save = 0
	loaded = await sm.load_slot(0)
	_check(not loaded, "D1 主档校验和不符且无 .bak → 读档失败")
	_check(_no_save == 1, "D2 广播 no_save_found（不把坏档当成功返回）", str(_no_save))
	_check(str(gm.current_scene_id) != "scene_broken", "D3 未把被篡改内容载入游戏状态", str(gm.current_scene_id))

	# ================= E. 云端 payload 校验和 =================
	# 本地：旧且干净（server_updated_at 早于云端）→ 云端更「新」应覆盖本地，但云端校验和坏了 → 两边都不动
	await _mock_reset()
	gm.current_scene_id = "scene_local"
	r = await sm.save_game()
	var local_main := _read_json(sm.slot_path(0))
	local_main["server_updated_at"] = "2025-01-01T00:00:00.000Z"
	local_main["local_dirty"] = false
	sm.seal_payload(local_main)
	_write_raw(sm.slot_path(0), JSON.stringify(local_main, "\t"))
	var local_text_before := JSON.stringify(_read_json(sm.slot_path(0)), "\t")
	var cloud_bad := local_main.duplicate(true)
	cloud_bad["scene_id"] = "scene_cloud"
	cloud_bad["checksum"] = "f".repeat(64)
	cloud_bad["timestamp"] = 1766100000.0
	await _mock_reset({"cloud": {"0": cloud_bad}})
	# mock 的 updated_at 由 cloud 行时间戳生成，保证晚于本地基线
	_checksum_fails.clear()
	_warnings.clear()
	var sres: Dictionary = await sm.sync_from_server(true)
	_check(int(sres.get("synced", -1)) == 0, "E1 云端校验和不符 → sync 不落本地", str(sres))
	_check(int(sres.get("uploaded", -1)) == 0, "E2 云端校验和不符 → 也不把本地传上去覆盖")
	_check(JSON.stringify(_read_json(sm.slot_path(0)), "\t") == local_text_before, "E3 本地档一字未动")
	var st: Dictionary = await _state()
	var cloud_now: Dictionary = (st.get("cloud", {}) as Dictionary).get("0", {})
	_check(str(cloud_now.get("checksum", "")) == "f".repeat(64) and str(cloud_now.get("scene_id", "")) == "scene_cloud",
		"E4 云端那份保持原样（没被本地覆盖）", str(cloud_now.get("scene_id", "")))
	_check(_checksum_fails.size() >= 1, "E5 广播 save_checksum_failed", str(_checksum_fails.size()))
	_check(sm.last_checksum_error != "", "E6 给出可读的校验失败说明", sm.last_checksum_error)
	_check(_warnings.size() >= 1, "E7 有面向玩家的告警", str(_warnings.size()))
	_check(await _count("POST", "/api/saves") == 0, "E8 云端损坏期间零上传（没有拿本地覆盖云端）",
		str(await _count("POST", "/api/saves")))
	var restored: bool = await sm.load_slot_from_cloud(0)
	_check(not restored and str(gm.current_scene_id) == "scene_local", "E9 云端损坏时拒绝载入，游戏状态不变")
	# 云端没有本地有：本地照样能上传（不因一次坏云端把整条链路堵死）
	await _mock_reset()
	var sres2: Dictionary = await sm.sync_from_server(true)
	_check(int(sres2.get("uploaded", -1)) == 1, "E10 云端为空时本地档仍正常上传", str(sres2))

	# ================= F. 大小上限 512KB =================
	_check(sm.MAX_SAVE_BYTES == 512 * 1024, "F1 客户端上限常量 = 512KB", str(sm.MAX_SAVE_BYTES))
	await _mock_reset()
	gm.current_scene_id = "scene_small"
	r = await sm.save_game()
	var small_text := JSON.stringify(_read_json(sm.slot_path(0)), "\t")
	gm.scene_state = {"phase": 0, "clue_ids": [], "big": "x".repeat(600 * 1024)}
	var posts_before: int = await _count("POST", "/api/saves")
	r = await sm.save_to_slot(0)
	_check(str(r.get("status", "")) == sm.STATUS_LOCAL_FAILED, "F2 超限 payload → 保存被拒（local_failed）", str(r.get("status", "")))
	_check(str(r.get("message", "")).contains("过大"), "F3 拒绝文案可读（含「过大」）", str(r.get("message", "")))
	_check(JSON.stringify(_read_json(sm.slot_path(0)), "\t") == small_text, "F4 超限时不写盘（原档未动）")
	_check(await _count("POST", "/api/saves") == posts_before, "F5 超限时不上传（零新请求）",
		str(await _count("POST", "/api/saves")) + " vs " + str(posts_before))
	gm.scene_state = {"phase": 0, "clue_ids": []}
	gm.current_scene_id = "scene_after_big"
	r = await sm.save_to_slot(0)
	_check(str(r.get("status", "")) == sm.STATUS_SYNCED, "F6 去掉大字段后保存恢复 synced", str(r.get("status", "")))

	# 边界：直接写 _write_slot_file（略小于 / 略大于上限）
	var under := {"save_version": sm.CURRENT_SAVE_VERSION, "case_id": "case_big", "scene_id": "scene_u", "slot": 1, "pad": "y".repeat(480 * 1024)}
	var w1: Dictionary = sm._write_slot_file(1, under, false)
	_check(not w1.get("error", true), "F7 480KB 档正常写入", str(w1.get("message", "")))
	var over := {"save_version": sm.CURRENT_SAVE_VERSION, "case_id": "case_big", "scene_id": "scene_o", "slot": 2, "pad": "z".repeat(520 * 1024)}
	var w2: Dictionary = sm._write_slot_file(2, over, false)
	_check(w2.get("error", false) and str(w2.get("message", "")).contains("过大"), "F8 520KB 档被拒", str(w2.get("message", "")))
	_check(not FileAccess.file_exists(sm.slot_path(2)), "F9 被拒的档未落盘")
	_check(sm.payload_bytes(under) <= sm.MAX_SAVE_BYTES, "F10 payload_bytes 口径与上限一致", str(sm.payload_bytes(under)))
	sm.clear_slot_local(1)
	sm.clear_slot_local(2)

	# ================= G. 跨标签页独占锁（探针侧：非 Web 平台 + 被占状态） =================
	_check(sm.tab_lock_state == "unsupported", "G1 非 Web 平台默认 unsupported（不报错）", sm.tab_lock_state)
	_check(not sm.is_write_blocked_by_tab(), "G2 非 Web 平台不阻塞写入")
	_check(sm._tab_lock_timer == null, "G3 非 Web 平台不安装锁轮询计时器")
	sm._tab_lock_state_override = "unavailable"
	_check(sm.is_write_blocked_by_tab(), "G4 锁被占（unavailable）→ is_write_blocked_by_tab=true")

	await _mock_reset()
	gm.current_scene_id = "scene_hold"
	var hold_text := JSON.stringify(_read_json(sm.slot_path(0)), "\t")
	var posts_hold: int = await _count("POST", "/api/saves")
	sm.last_save_result = {}
	r = await sm.save_to_slot(0)
	_check(str(r.get("status", "")) == sm.STATUS_BLOCKED, "G5 被占时手动保存 → blocked", str(r.get("status", "")))
	_check(str(r.get("message", "")) == sm.TAB_BLOCKED_TEXT, "G6 提示「已在另一个标签页打开，本页不会保存进度」", str(r.get("message", "")))
	_check(JSON.stringify(_read_json(sm.slot_path(0)), "\t") == hold_text, "G7 被占时本地零写入")
	_check(await _count("POST", "/api/saves") == posts_hold, "G8 被占时零上传", str(await _count("POST", "/api/saves")))
	r = await sm.save_game()
	_check(str(r.get("status", "")) == sm.STATUS_BLOCKED, "G9 被占时 save_game → blocked")
	var as_res: Dictionary = await sm.auto_save("probe")
	_check(as_res.get("skipped", false) and str(as_res.get("reason", "")) == "other_tab", "G10 被占时自动存档 skipped/other_tab", str(as_res))
	var wf_res: Dictionary = await sm.web_flush_save()
	_check(wf_res.get("skipped", false) and str(wf_res.get("reason", "")) == "other_tab", "G11 被占时切后台兜底 skipped/other_tab", str(wf_res))
	var ex_res: Dictionary = await sm.save_before_exit()
	_check(ex_res.get("skipped", false) and str(ex_res.get("reason", "")) == "other_tab", "G12 被占时退出前保存 skipped/other_tab", str(ex_res))
	var clr: Dictionary = await sm.clear_slot(0)
	_check(clr.get("error", false) and str(clr.get("message", "")) == sm.TAB_BLOCKED_TEXT, "G13 被占时删档被拒（含提示）", str(clr.get("message", "")))
	_check(FileAccess.file_exists(sm.slot_path(0)), "G14 被占时存档文件未被删")
	var sync_res: Dictionary = await sm.sync_from_server(true)
	_check(sync_res.get("skipped", false) and str(sync_res.get("reason", "")) == "other_tab", "G15 被占时云端同步 skipped/other_tab", str(sync_res))
	var wr: Dictionary = sm._write_slot_file(0, {"save_version": sm.CURRENT_SAVE_VERSION, "case_id": "case_x", "scene_id": "scene_x"}, false)
	_check(wr.get("error", false) and str(wr.get("message", "")) == sm.TAB_BLOCKED_TEXT, "G16 被占时底层写盘也被拒")
	_check(not await sm._upload_local_slot(0), "G17 被占时单槽上传返回 false")
	var srv: Dictionary = await sm._save_to_server()
	_check(srv.get("error", false), "G18 被占时 _save_to_server 返回 error")
	_check(JSON.stringify(_read_json(sm.slot_path(0)), "\t") == hold_text, "G19 整轮被占操作后本地档仍原样")
	_check(await _count("POST", "/api/saves") == posts_hold and await _count("DELETE", "/api/saves/slot/0") == 0,
		"G20 整轮被占操作零上传零删除")
	_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_BLOCKED, "G21 last_save_result 如实反映 blocked")

	# 锁状态收敛：进入 unavailable 时发信号 + 提示（只发一次）
	_tab_blocks = 0
	_warnings.clear()
	sm.last_tab_block_message = ""
	sm._tab_lock_state_override = ""
	sm._apply_tab_lock_state("unavailable")
	_check(_tab_blocks == 1 and sm.last_tab_block_message == sm.TAB_BLOCKED_TEXT, "G22 锁被占时广播 save_blocked_by_tab + 提示文案", str(_tab_blocks))
	_check(_warnings.size() == 1, "G23 锁被占时弹一次告警", str(_warnings.size()))
	sm._apply_tab_lock_state("unavailable")
	_check(_tab_blocks == 1, "G24 重复轮询不重复告警")
	sm._apply_tab_lock_state("held")
	_check(not sm.is_write_blocked_by_tab() and sm.tab_lock_state == "held", "G25 拿到锁（held）→ 解除只读")
	gm.current_scene_id = "scene_unblocked"
	r = await sm.save_to_slot(0)
	_check(str(r.get("status", "")) == sm.STATUS_SYNCED and sm.verify_payload_checksum(_read_json(sm.slot_path(0))),
		"G26 解除阻塞后保存恢复正常且校验和自洽", str(r.get("status", "")))

	print("")
	print("P2_CHECKSUM_TABLOCK_RESULT pass=%d fail=%d" % [_pass, _fail])
	if _fail == 0:
		print("P2_CHECKSUM_TABLOCK_OK")
	quit(0 if _fail == 0 else 1)
