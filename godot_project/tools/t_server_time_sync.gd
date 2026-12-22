extends SceneTree

## 探针：存档冲突裁决不得依赖客户端时钟（只比服务端 updated_at）。
## 全程指向 tools/mock_backend.py，不触真实后端、不写生产库。
##
## 用法：
##   python3 godot_project/tools/mock_backend.py 5399 &
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project \
##     --script res://tools/t_server_time_sync.gd
##
## 覆盖：本地时钟 ±1 天（dirty / clean）、云端被别的设备更新、老档兼容、正常保存链路回填服务端时间。

const MOCK_USER_ID := "mock_user_a"
const T0 := 1766000000000          # 服务端基线时间（毫秒）
const T1 := 1766000060000          # 服务端更晚的时间（+60s）
const DAY_MS := 86400000

var mock := ""
var _pass := 0
var _fail := 0

func _initialize() -> void:
	call_deferred("_run")

func _iso(ms: int) -> String:
	return Time.get_datetime_string_from_unix_time(int(ms / 1000), false) + ".%03dZ" % (ms % 1000)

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

func _write_json(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()

func _run() -> void:
	mock = OS.get_environment("MOCK_URL")
	if mock.is_empty():
		mock = "http://127.0.0.1:5399"
	var api = root.get_node_or_null("APIManager")
	var auth = root.get_node_or_null("AuthManager")
	var gm = root.get_node_or_null("GameManager")
	var sm = root.get_node_or_null("SaveManager")
	if api == null or auth == null or gm == null or sm == null:
		print("[FAIL] 缺少 autoload")
		_fail += 1
		quit(1)
		return

	# 身份：已登录账号（只设内存态，不发信号，避免登录链路的隐式同步干扰用例）
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": MOCK_USER_ID, "username": "mockA", "email": "mock@example.com"}
	auth.session_token = "mock-token-a"
	api.base_url = mock
	api.auth_token = "mock-token-a"
	api.is_online = true
	api.guest_id = ""

	var health: Dictionary = await _http(HTTPClient.METHOD_GET, mock + "/api/health")
	_check(int(health.get("code", 0)) == 200, "mock 后端可用", str(health.get("code", -1)))

	# ---------- A：客户端时钟 +1 天，本地 dirty（离线新进度），云端停在基线 → 本地赢 ----------
	await _reset({"0": _cloud_row("case_cloud_old", T0, T0)}, T1)
	_plant_local(0, _local_row("case_local_new", T0 + DAY_MS, _iso(T0), true))
	var r: Dictionary = await sm.sync_from_server(true)
	var st: Dictionary = await _state()
	_check(str(st["cloud"].get("0", {}).get("case_id", "")) == "case_local_new", "A 时钟+1天/dirty：云端旧档不覆盖本地新进度（本地已上传）", JSON.stringify(st["cloud"].get("0", {}).get("case_id", "")))
	_check(int(st["uploads"].size()) == 1, "A 上传 1 次", str(st["uploads"].size()))
	var f: Dictionary = _read_json(sm.slot_path(0))
	_check(str(f.get("case_id", "")) == "case_local_new", "A 本地文件仍是本地新进度", str(f.get("case_id", "")))
	_check(str(f.get("server_updated_at", "")) == _iso(T1), "A 本地回填服务端时间", str(f.get("server_updated_at", "")))
	_check(bool(f.get("local_dirty", true)) == false, "A 上传后本地不再 dirty", str(f.get("local_dirty", "")))
	_check(int(f.get("timestamp", 0)) == int((T0 + DAY_MS) / 1000), "A 客户端 timestamp 保持原样（不参与裁决）", str(f.get("timestamp", 0)))

	# ---------- B：客户端时钟 -1 天，本地 dirty，云端停在基线 → 本地赢 ----------
	await _reset({"0": _cloud_row("case_cloud_old", T0, T0)}, T1)
	_plant_local(0, _local_row("case_local_new", T0 - DAY_MS, _iso(T0), true))
	await sm.sync_from_server(true)
	st = await _state()
	_check(str(st["cloud"].get("0", {}).get("case_id", "")) == "case_local_new", "B 时钟-1天/dirty：本地新进度不被云端旧档覆盖", JSON.stringify(st["cloud"].get("0", {}).get("case_id", "")))
	f = _read_json(sm.slot_path(0))
	_check(str(f.get("server_updated_at", "")) == _iso(T1) and not bool(f.get("local_dirty", true)), "B 本地回填服务端时间且清 dirty", str(f.get("server_updated_at", "")))

	# ---------- C：客户端时钟 +1 天，但本地是旧档（clean），云端已被别的设备更新 → 云端赢 ----------
	await _reset({"0": _cloud_row("case_cloud_new", T1, T1)}, T1)
	_plant_local(0, _local_row("case_local_old", T0 + DAY_MS, _iso(T0), false))
	await sm.sync_from_server(true)
	st = await _state()
	f = _read_json(sm.slot_path(0))
	_check(str(f.get("case_id", "")) == "case_cloud_new", "C 时钟+1天/clean：云端新档覆盖本地旧档（时钟前调无效）", str(f.get("case_id", "")))
	_check(str(f.get("server_updated_at", "")) == _iso(T1), "C 本地被云端覆盖后带服务端时间", str(f.get("server_updated_at", "")))
	_check(int(st["uploads"].size()) == 0, "C 未上传本地旧档", str(st["uploads"].size()))
	_check(str(st["cloud"].get("0", {}).get("case_id", "")) == "case_cloud_new", "C 云端未被改写", str(st["cloud"].get("0", {}).get("case_id", "")))

	# ---------- D：客户端时钟 -1 天，本地是 clean 的新档，云端旧档 → 本地赢 ----------
	await _reset({"0": _cloud_row("case_cloud_old", T0, T0)}, T1)
	_plant_local(0, _local_row("case_local_new", T0 - DAY_MS, _iso(T1), false))
	await sm.sync_from_server(true)
	st = await _state()
	_check(str(st["cloud"].get("0", {}).get("case_id", "")) == "case_local_new", "D 时钟-1天/clean：本地新档盖过云端旧档（时钟回拨无效）", str(st["cloud"].get("0", {}).get("case_id", "")))
	_check(int(st["uploads"].size()) == 1, "D 上传 1 次", str(st["uploads"].size()))

	# ---------- E：本地 dirty 分叉（基线 T0），云端在基线后被别的设备写过（T1）→ 云端赢，本地进 .bak ----------
	await _reset({"0": _cloud_row("case_cloud_other", T1, T1)}, T1)
	_plant_local(0, _local_row("case_local_branch", T0 + DAY_MS, _iso(T0), true))
	await sm.sync_from_server(true)
	st = await _state()
	f = _read_json(sm.slot_path(0))
	var bak: Dictionary = _read_json(sm.slot_backup_path(0))
	_check(str(f.get("case_id", "")) == "case_cloud_other", "E 云端在基线后更新过：云端赢", str(f.get("case_id", "")))
	_check(str(bak.get("case_id", "")) == "case_local_branch", "E 本地分叉进度留在 .bak 可回退", str(bak.get("case_id", "")))
	_check(int(st["uploads"].size()) == 0, "E 未把分叉本地推上云端", str(st["uploads"].size()))

	# ---------- F：正常时钟不回归（本地旧→云端赢 / 本地新→本地赢） ----------
	await _reset({"0": _cloud_row("case_cloud_new", T1, T1)}, T1)
	_plant_local(0, _local_row("case_local_old", T0, _iso(T0), false))
	await sm.sync_from_server(true)
	_check(str(_read_json(sm.slot_path(0)).get("case_id", "")) == "case_cloud_new", "F1 正常时钟：云端较新 → 覆盖本地")
	await _reset({"0": _cloud_row("case_cloud_old", T0, T0)}, T1)
	_plant_local(0, _local_row("case_local_new", T1, _iso(T1), false))
	await sm.sync_from_server(true)
	st = await _state()
	_check(str(st["cloud"].get("0", {}).get("case_id", "")) == "case_local_new", "F2 正常时钟：本地较新 → 上传本地")

	# ---------- G：在线保存链路回填服务端时间 + 再次同步不重复上传 ----------
	await _reset({}, T1)
	sm.clear_slot_local(0)
	sm.clear_slot_local(1)
	sm.clear_slot_local(2)
	gm.current_case_id = "case_saved_now"
	gm.current_scene_id = "scene1"
	gm.current_slot = 0
	var saved: Dictionary = await sm.save_to_slot(0)
	st = await _state()
	f = _read_json(sm.slot_path(0))
	_check(str(saved.get("status", "")) == "synced", "G1 在线保存状态 synced", str(saved.get("status", "")))
	_check(str(saved.get("server_updated_at", "")) == _iso(T1), "G2 保存结果带回服务端时间", str(saved.get("server_updated_at", "")))
	_check(str(f.get("server_updated_at", "")) == _iso(T1) and not bool(f.get("local_dirty", true)), "G3 本地槽位记下服务端时间且 dirty=false", str(f.get("server_updated_at", "")) + " dirty=" + str(f.get("local_dirty", "")))
	_check(int(st["uploads"].size()) == 1, "G4 上传 1 次", str(st["uploads"].size()))
	await sm.sync_from_server(true)
	st = await _state()
	_check(int(st["uploads"].size()) == 1, "G5 刚同步完再 sync 不重复上传", str(st["uploads"].size()))
	var meta: Dictionary = sm.get_slot_meta(0)
	_check(int(meta.get("server_timestamp", 0)) == int(T1 / 1000) and bool(meta.get("local_dirty", true)) == false, "G6 slot_meta 暴露 server_timestamp 且不 dirty", JSON.stringify({"server_timestamp": meta.get("server_timestamp", 0), "local_dirty": meta.get("local_dirty", true)}))
	_check(int(sm.effective_timestamp(meta)) == int(T1 / 1000), "G7 展示/排序时间用服务端时间", str(sm.effective_timestamp(meta)))

	# ---------- H：老档（无 server_updated_at / local_dirty）兼容 ----------
	await _reset({"0": _cloud_row("case_cloud_new", T1, T1)}, T1)
	sm.clear_slot_local(0)
	_write_json(sm.slot_path(0), {"save_version": 1, "slot": 0, "case_id": "case_legacy_old", "scene_id": "s_old", "timestamp": int(T0 / 1000)})
	await sm.sync_from_server(true)
	f = _read_json(sm.slot_path(0))
	_check(str(f.get("case_id", "")) == "case_cloud_new", "H1 老档（无服务端时间）仍按旧 timestamp 裁决：云端新→覆盖本地", str(f.get("case_id", "")))
	_check(str(f.get("server_updated_at", "")) == _iso(T1), "H2 老档被云端覆盖后补上服务端时间", str(f.get("server_updated_at", "")))
	await _reset({"0": _cloud_row("case_cloud_old", T0, T0)}, T1)
	sm.clear_slot_local(0)
	_write_json(sm.slot_path(0), {"save_version": 1, "slot": 0, "case_id": "case_legacy_new", "scene_id": "s_new", "timestamp": int(T1 / 1000)})
	await sm.sync_from_server(true)
	st = await _state()
	_check(str(st["cloud"].get("0", {}).get("case_id", "")) == "case_legacy_new", "H3 老档本地较新 → 上传", str(st["cloud"].get("0", {}).get("case_id", "")))
	f = _read_json(sm.slot_path(0))
	_check(str(f.get("server_updated_at", "")) == _iso(T1) and not bool(f.get("local_dirty", true)), "H4 老档上传后补上服务端时间", str(f.get("server_updated_at", "")))

	# ---------- I：服务端时间解析（不同 ISO 形态） ----------
	_check(sm.server_time_ms("2026-12-19T10:40:06.716Z") == sm.server_time_ms("2026-12-19T10:40:06.716+00:00"), "I1 Z 与 +00:00 等价")
	_check(sm.server_time_ms("2026-12-19T18:40:06+08:00") == sm.server_time_ms("2026-12-19T10:40:06Z"), "I2 +08:00 换算到 UTC")
	_check(sm.server_time_ms("") == 0 and sm.server_time_ms("garbage") == 0, "I3 非法输入返回 0")

	# 清理本机 mock 命名空间
	for i in 3:
		sm.clear_slot_local(i)

	print("ASSERT pass=", _pass, " fail=", _fail)
	if _fail == 0:
		print("SERVER_TIME_SYNC_OK — 冲突裁决只认服务端时间，客户端时钟 ±1 天不影响胜负")
	quit(0 if _fail == 0 else 1)

func _cloud_row(case_id: String, ts_ms: int, updated_ms: int) -> Dictionary:
	return {"save_version": 1, "slot": 0, "case_id": case_id, "scene_id": "s_cloud",
		"difficulty": 1, "timestamp": int(ts_ms / 1000), "updated_at": _iso(updated_ms),
		"collected_clues": [], "scene_state": {}}

func _local_row(case_id: String, ts_ms: int, server_updated_at: String, dirty: bool) -> Dictionary:
	return {"save_version": 1, "slot": 0, "case_id": case_id, "scene_id": "s_local",
		"difficulty": 1, "timestamp": int(ts_ms / 1000), "server_updated_at": server_updated_at,
		"local_dirty": dirty, "collected_clues": [], "scene_state": {}}

func _plant_local(slot: int, data: Dictionary) -> void:
	var sm = root.get_node_or_null("SaveManager")
	sm.clear_slot_local(slot)
	_write_json(sm.slot_path(slot), data)

func _reset(cloud: Dictionary, server_now_ms: int) -> void:
	await _http(HTTPClient.METHOD_POST, mock + "/mock/reset", {"cloud": cloud, "server_now_ms": server_now_ms})

func _state() -> Dictionary:
	var st: Dictionary = await _http(HTTPClient.METHOD_GET, mock + "/mock/state")
	return st.get("data", {})
