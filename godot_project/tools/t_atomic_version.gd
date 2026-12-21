extends SceneTree

## 探针：本地存档原子写入（6）+ save_version 读档版本闸门与迁移链（7）。
## 全程指向 tools/mock_backend.py，不触真实后端、不写生产库。
##
## 用法：
##   python3 godot_project/tools/mock_backend.py 5399 &
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project \
##     --script res://tools/t_atomic_version.gd
##
## 覆盖：正常原子写（无 .tmp 残留 / .bak 是上一版）、模拟写一半中断、首次存档失败、
##       目标损坏 + .bak 恢复、残留 .tmp 清理、老档缺 save_version 正常读并写回补字段、
##       高版本拒绝读取（文件字节不变 / 不上传 / 有提示）、云端高版本拒绝落地、
##       迁移链按版本号顺序执行、缺迁移步骤拒绝。

const MOCK_USER_ID := "mock_user_atomic"
const T1 := 1766000100000          # mock 服务端基线时间（毫秒）

var mock := ""
var _pass := 0
var _fail := 0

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

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	return d if d is Dictionary else {}

func _file_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var t := f.get_as_text()
	f.close()
	return t

func _plant(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()

func _uploads() -> int:
	var st: Dictionary = await _http(HTTPClient.METHOD_GET, mock + "/mock/state")
	return int((st.get("data", {}) as Dictionary).get("uploads", []).size())

func _mock_reset(cloud: Dictionary = {}) -> void:
	await _http(HTTPClient.METHOD_POST, mock + "/mock/reset", {"cloud": cloud, "server_now_ms": T1})

## 清掉槽位的三个文件（主档 / 备份 / 临时）
func _wipe(sm, slot: int) -> void:
	DirAccess.remove_absolute(sm.slot_path(slot))
	DirAccess.remove_absolute(sm.slot_backup_path(slot))
	DirAccess.remove_absolute(sm.slot_tmp_path(slot))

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
		_fail += 1
		quit(1)
		return

	settings.set_setting("auto_save_enabled", false)
	if api._probe_timer != null:
		api._probe_timer.stop()

	# 登录身份（内存态），先指向 mock 再切断：本探针大部分用例纯本地，需要网络时才显式接回
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": MOCK_USER_ID, "username": "mockAtomic", "email": "mockatomic@example.com"}
	auth.session_token = "mock-token-atomic"
	api.base_url = mock
	api.auth_token = ""
	api.guest_id = ""
	api.is_online = false
	gm.current_case_id = "case_atomic"
	gm.current_scene_id = "scene_v1"
	gm.current_slot = 0
	gm.is_guest = false

	# 等 APIManager 启动期健康探测（失败后 5s 重试一次）跑完，避免它在用例中途翻 is_online
	await create_timer(6.5).timeout
	api.is_online = false
	await _mock_reset()
	for i in 3:
		_wipe(sm, i)

	var main_path: String = sm.slot_path(0)
	var bak_path: String = sm.slot_backup_path(0)
	var tmp_path: String = sm.slot_tmp_path(0)

	# ================= 6. 原子写入 =================

	# ---------- A：首次正常写入 ----------
	var r: Dictionary = await sm.save_to_slot(0)
	_check(bool(r.get("local_saved", false)), "A1 首次保存本地成功", str(r.get("status", "")))
	_check(FileAccess.file_exists(main_path), "A2 主档已存在")
	var j: Dictionary = _read_json(main_path)
	_check(not j.is_empty() and str(j.get("case_id", "")) == "case_atomic" and str(j.get("scene_id", "")) == "scene_v1", "A3 主档可解析且内容正确")
	_check(int(j.get("save_version", 0)) == sm.CURRENT_SAVE_VERSION, "A4 主档带 save_version=CURRENT", str(j.get("save_version", 0)))
	_check(not FileAccess.file_exists(tmp_path), "A5 无 .tmp 残留")
	_check(not FileAccess.file_exists(bak_path), "A6 首次保存不产生 .bak（无可备份旧档）")

	# ---------- B：第二次写入 → .bak 是上一版 ----------
	gm.current_scene_id = "scene_v2"
	r = await sm.save_to_slot(0)
	_check(bool(r.get("local_saved", false)), "B1 第二次保存本地成功")
	j = _read_json(main_path)
	_check(str(j.get("scene_id", "")) == "scene_v2", "B2 主档已是新内容", str(j.get("scene_id", "")))
	var b: Dictionary = _read_json(bak_path)
	_check(str(b.get("scene_id", "")) == "scene_v1", "B3 .bak 是上一版内容", str(b.get("scene_id", "")))
	_check(not FileAccess.file_exists(tmp_path), "B4 写入后无 .tmp 残留")

	# ---------- C：模拟写入中途中断（abort：只写了一半 tmp 进程就被杀） ----------
	var main_before := _file_text(main_path)
	sm._fault_inject = "abort"
	gm.current_scene_id = "scene_v3"
	r = await sm.save_to_slot(0)
	sm._fault_inject = ""
	_check(bool(r.get("error", false)) and str(r.get("status", "")) == "local_failed", "C1 写入中断如实报 local_failed", str(r.get("status", "")))
	_check(_file_text(main_path) == main_before, "C2 主档原文未损（逐字节相同）")
	_check(FileAccess.file_exists(tmp_path) and _read_json(tmp_path).is_empty(), "C3 中断留下的半截 .tmp 存在且不可解析")
	_check(sm.get_slot_meta(0).get("exists", false) and str(sm.get_slot_meta(0).get("scene_id", "")) == "scene_v2", "C4 列表仍显示旧档 scene_v2")
	var loaded: bool = await sm.load_slot(0)
	_check(loaded and str(gm.current_scene_id) == "scene_v2", "C5 读档拿到旧数据 scene_v2", str(gm.current_scene_id))

	# 残留 .tmp 不干扰下一次正常写入，且写入时被清掉
	gm.current_scene_id = "scene_v4"
	r = await sm.save_to_slot(0)
	_check(bool(r.get("local_saved", false)) and str(_read_json(main_path).get("scene_id", "")) == "scene_v4", "C6 残留 .tmp 后下一次正常写入成功", str(r.get("status", "")))
	_check(not FileAccess.file_exists(tmp_path), "C7 成功写入后无 .tmp 残留")

	# ---------- D：校验失败（截断内容走正常校验路径被拦住） ----------
	main_before = _file_text(main_path)
	sm._fault_inject = "corrupt"
	gm.current_scene_id = "scene_v5"
	r = await sm.save_to_slot(0)
	sm._fault_inject = ""
	_check(bool(r.get("error", false)) and str(r.get("status", "")) == "local_failed", "D1 截断内容被校验拦住（local_failed）", str(r.get("message", "")))
	_check(_file_text(main_path) == main_before, "D2 校验失败主档未动")
	_check(not FileAccess.file_exists(tmp_path), "D3 校验失败后 .tmp 已清理")
	loaded = await sm.load_slot(0)
	_check(loaded and str(gm.current_scene_id) == "scene_v4", "D4 读档仍是旧数据 scene_v4", str(gm.current_scene_id))

	# ---------- E：首次存档就失败（目标不存在 + 半截 tmp） ----------
	_wipe(sm, 1)
	sm._fault_inject = "abort"
	gm.current_scene_id = "scene_first_fail"
	r = await sm.save_to_slot(1)
	_check(bool(r.get("error", false)), "E1 首次存档失败如实报错", str(r.get("status", "")))
	_check(not FileAccess.file_exists(sm.slot_path(1)), "E2 目标文件未被创建")
	_check(not sm.get_slot_meta(1).get("exists", false), "E3 槽位 1 视为不存在（读不到坏数据）")
	_check(not await sm.load_slot(1), "E4 读档失败且不加载半截数据")
	sm._fault_inject = "corrupt"
	r = await sm.save_to_slot(1)
	sm._fault_inject = ""
	_check(bool(r.get("error", false)) and not FileAccess.file_exists(sm.slot_path(1)), "E5 首次存档校验失败也不落坏文件")
	_check(not FileAccess.file_exists(sm.slot_tmp_path(1)), "E6 首次存档校验失败无 .tmp 残留")
	_wipe(sm, 1)

	# ---------- F：主档被截断 + .bak 完好 → 读档从 .bak 恢复 ----------
	gm.current_scene_id = "scene_v6"
	await sm.save_to_slot(0)   # 主档 = scene_v6, .bak = scene_v4
	_plant(main_path, _file_text(main_path).substr(0, 40))   # 人为截断主档
	_check(_read_json(main_path).is_empty(), "F1 主档已被截断成非法 JSON")
	loaded = await sm.load_slot(0)
	_check(loaded and str(gm.current_scene_id) == "scene_v4", "F2 主档损坏时从 .bak 恢复旧数据", str(gm.current_scene_id))
	_check(not str(sm.last_backup_restore_message).is_empty(), "F3 给出「已从备份恢复」提示", sm.last_backup_restore_message)
	_check(str(_read_json(main_path).get("scene_id", "")) == "scene_v4", "F4 主档已用备份内容自愈")
	_check(str(_read_json(bak_path).get("scene_id", "")) == "scene_v4", "F5 .bak 未被损坏主档覆盖")

	# ================= 7. save_version 读档闸门 =================

	# ---------- G：老档缺 save_version → 正常读 + 写回补字段 ----------
	var legacy := {
		"case_id": "case_legacy", "scene_id": "scene_legacy", "slot": 0,
		"timestamp": 1700000000, "difficulty": 1, "clue_count": 3,
		"clues": ["c1", "c2", "c3"], "label": "老档",
	}
	_wipe(sm, 0)
	_plant(main_path, JSON.stringify(legacy, "\t"))
	_check(not _read_json(main_path).has("save_version"), "G1 植入的老档确实没有 save_version")
	loaded = await sm.load_slot(0)
	_check(loaded and str(gm.current_case_id) == "case_legacy" and str(gm.current_scene_id) == "scene_legacy", "G2 老档正常读入", str(gm.current_case_id) + "/" + str(gm.current_scene_id))
	_check(int(_read_json(main_path).get("clue_count", 0)) == 3 and str(_read_json(main_path).get("label", "")) == "老档", "G3 老档内容完整保留")
	_check(int(_read_json(main_path).get("save_version", 0)) == sm.CURRENT_SAVE_VERSION, "G4 写回后补上 save_version=CURRENT", str(_read_json(main_path).get("save_version", 0)))
	var legacy2 := legacy.duplicate(true)
	legacy2["case_id"] = "case_legacy_direct"
	var prep_direct: Dictionary = sm._prepare_payload_for_read(legacy2)
	_check(bool(prep_direct.get("ok", false)) and bool(prep_direct.get("needs_backfill", false)), "G5 缺字段 → ok + needs_backfill")

	# ---------- H：高版本档 → 明确拒绝，文件字节不变、不上传、有提示 ----------
	api.auth_token = "mock-token-atomic"       # 接回网络身份，验证「不上传」
	api.is_online = true
	await _mock_reset()
	var up0: int = await _uploads()
	var future := {
		"case_id": "case_future", "scene_id": "scene_future", "slot": 0,
		"save_version": 99, "timestamp": 1900000000, "difficulty": 1, "clue_count": 9,
	}
	_wipe(sm, 0)
	_wipe(sm, 1)
	_plant(main_path, JSON.stringify(future, "\t"))
	var future_bytes := _file_text(main_path)
	# GDScript lambda 捕获的是值拷贝：用字典当容器才能把回调结果带出来
	var captured := {"slot": -1, "msg": ""}
	sm.save_version_rejected.connect(func(slot, msg):
		captured["slot"] = slot
		captured["msg"] = msg)
	sm.last_save_reject_message = ""
	loaded = await sm.load_slot(0)
	_check(not loaded, "H1 高版本档拒绝读取（load_slot 返回 false）")
	_check(str(sm.last_save_reject_message).contains("99") and str(sm.last_save_reject_message).contains("更高版本"), "H2 给出可读提示", sm.last_save_reject_message)
	_check(int(captured["slot"]) == 0 and str(captured["msg"]) == sm.last_save_reject_message, "H3 发出 save_version_rejected 信号", str(captured["slot"]))
	_check(_file_text(main_path) == future_bytes, "H4 本地文件字节未变")
	_check(str(gm.current_case_id) != "case_future", "H5 内存态没有被高版本档污染", str(gm.current_case_id))
	_check(not await sm._upload_local_slot(0), "H6 高版本档不会被上传")
	_check(await _uploads() == up0, "H7 云端零上传", str(await _uploads()))
	_check(not sm._restore_from_dict(future), "H8 _restore_from_dict 同样拒绝")

	# ---------- I：云端高版本档 → 不落地、不覆盖本地、不计 synced ----------
	gm.current_case_id = "case_atomic"
	gm.current_scene_id = "scene_local"
	_wipe(sm, 0)
	_plant(main_path, JSON.stringify({
		"case_id": "case_local", "scene_id": "scene_local", "slot": 0,
		"save_version": 1, "timestamp": T1 / 1000, "server_updated_at": "2026-12-20T10:00:00.000Z",
		"local_dirty": false, "difficulty": 1,
	}, "\t"))
	var local_bytes := _file_text(main_path)
	await _mock_reset({"0": {
		"case_id": "case_cloud_future", "scene_id": "scene_cloud_future", "slot": 0,
		"save_version": 77, "timestamp": int(T1 / 1000) + 100,
		"updated_at": "2026-12-20T11:00:00.000Z",
	}})
	sm.last_save_reject_message = ""
	var sync_res: Dictionary = await sm.sync_from_server(true)
	_check(int(sync_res.get("synced", -1)) == 0, "I1 云端高版本档不落地（synced=0）", str(sync_res))
	_check(_file_text(main_path) == local_bytes, "I2 本地文件字节未变（未被云端高版本覆盖）")
	_check(str(sm.last_save_reject_message).contains("77"), "I3 给出云端高版本拒绝提示", sm.last_save_reject_message)
	_check(not await sm._restore_slot_from_server(0), "I4 从云端拉取同槽位也被拒绝")

	# ---------- J：当前版本云端档读档不回归 ----------
	await _mock_reset({"0": {
		"case_id": "case_cloud_ok", "scene_id": "scene_cloud_ok", "slot": 0,
		"save_version": 1, "timestamp": int(T1 / 1000),
		"updated_at": "2026-12-20T12:00:00.000Z",
	}})
	_wipe(sm, 0)
	_check(await sm._restore_slot_from_server(0), "J1 当前版本云端档正常读回")
	_check(str(gm.current_case_id) == "case_cloud_ok" and str(gm.current_scene_id) == "scene_cloud_ok", "J2 云端档内容正确", str(gm.current_case_id))
	_check(str(_read_json(main_path).get("server_updated_at", "")) == "2026-12-20T12:00:00.000Z", "J3 云端档落地带服务端时间")

	# ---------- K：迁移链按版本号顺序执行 ----------
	var trace: Array = []
	sm._read_target_version = 3
	sm.register_migration(0, func(d):
		trace.append(0)
		var out: Dictionary = d.duplicate(true)
		out["mig_0_to_1"] = true
		return out)
	sm.register_migration(1, func(d):
		trace.append(1)
		var out: Dictionary = d.duplicate(true)
		out["mig_1_to_2"] = true
		return out)
	sm.register_migration(2, func(d):
		trace.append(2)
		var out: Dictionary = d.duplicate(true)
		out["mig_2_to_3"] = true
		return out)
	var old_payload := {"case_id": "case_old", "scene_id": "scene_old", "save_version": 0, "timestamp": 1}
	var prep: Dictionary = sm._prepare_payload_for_read(old_payload)
	_check(bool(prep.get("ok", false)), "K1 v0 档迁移成功")
	_check(trace == [0, 1, 2], "K2 迁移按版本号顺序逐级执行", str(trace))
	var migrated: Dictionary = prep.get("data", {})
	_check(int(migrated.get("save_version", 0)) == 3 and bool(migrated.get("mig_0_to_1", false)) and bool(migrated.get("mig_2_to_3", false)), "K3 迁移后版本=3 且各级字段齐全")
	_check(bool(prep.get("needs_backfill", false)) and int(prep.get("migrated_from", -1)) == 0, "K4 标记 migrated_from=0 / needs_backfill")
	# 缺 save_version 的老档在 target=3 时视为当前兼容版本，不跑迁移
	trace.clear()
	var no_ver := {"case_id": "case_nover", "scene_id": "scene_nover", "timestamp": 1}
	prep = sm._prepare_payload_for_read(no_ver)
	_check(bool(prep.get("ok", false)) and trace.is_empty() and int(prep.get("data", {}).get("save_version", 0)) == 3, "K5 缺字段老档视为当前兼容版本（不跑迁移）", str(trace))
	# 高版本相对 target 也拒绝
	prep = sm._prepare_payload_for_read({"case_id": "x", "save_version": 4})
	_check(not prep.get("ok", false) and str(prep.get("reason", "")) == "future_version", "K6 高于目标版本仍拒绝", str(prep.get("reason", "")))
	# 缺迁移步骤 → 拒绝并给出可读提示
	sm.clear_migrations()
	prep = sm._prepare_payload_for_read(old_payload)
	_check(not prep.get("ok", false) and str(prep.get("reason", "")) == "no_migration", "K7 缺迁移步骤 → 拒绝", str(prep.get("reason", "")))
	_check(str(prep.get("message", "")).contains("v0") and str(prep.get("message", "")).contains("v3"), "K8 缺步骤提示可读", str(prep.get("message", "")))
	sm._read_target_version = sm.CURRENT_SAVE_VERSION
	sm.clear_migrations()

	# ---------- L：版本常量与写入口 ----------
	_check(sm.CURRENT_SAVE_VERSION == 1 and sm.save_version == 1, "L1 CURRENT_SAVE_VERSION 与 save_version 均为 1")
	gm.current_case_id = "case_atomic"
	gm.current_scene_id = "scene_ver"
	api.auth_token = ""
	api.is_online = false
	await sm.save_to_slot(0)
	_check(int(_read_json(main_path).get("save_version", 0)) == sm.CURRENT_SAVE_VERSION, "L2 新写档带 save_version=CURRENT")

	# ---------- 清理 ----------
	sm._fault_inject = ""
	sm.clear_migrations()
	sm._read_target_version = sm.CURRENT_SAVE_VERSION
	settings.set_setting("auto_save_enabled", true)
	api.auth_token = ""
	api.guest_id = ""
	api.is_online = false
	api.base_url = "http://127.0.0.1:1"
	for i in 3:
		_wipe(sm, i)

	print("ASSERT pass=", _pass, " fail=", _fail)
	if _fail == 0:
		print("ATOMIC_VERSION_OK")
	quit(0 if _fail == 0 else 1)
