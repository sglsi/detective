extends SceneTree
## 云端存档 payload 形状 / 校验和对齐端到端探针（隔离后端，绝不连真实库）
##
## 跑法（先起隔离后端）：
##   (cd backend && PORT=3100 SQLITE_PATH=/tmp/payload_align.db STORAGE_MODE=local node src/server.js &)
##   E2E_BASE=http://127.0.0.1:3100 $GODOT --headless --path godot_project --script res://tools/t_cloud_payload_roundtrip.gd
## 无 E2E_BASE 时输出 SKIP 并退出 0（CI 不依赖它）。
##
## 断言：
##   A 真实上传（seal → POST）→ 原始 GET：响应是「payload 原样平铺 + 服务端信封 `_meta`」，
##     payload 去掉 `_meta` 后 verify_payload_checksum **直接** 通过（不走兜底分支）；
##   B timestamp 整数秒往返一致（服务端 JSON 文本里无小数点、客户端取回等值），scene_id/case_id 等完整；
##   C 信封字段只在 `_meta`（顶层不再混 id/user_id/updated_at），`_meta.updated_at` 有值；
##   D 客户端走新形状恢复：本地清空后 load_slot 从云端拉回、校验不报不匹配、本地文件不含 `_meta`；
##   E 旧形状兼容：信封平铺在顶层时严格校验失败但 `_cloud_payload_corrupt` 兜底仍放行。

const CASE_ID := "case_payload_align"
const SCENE_ID := "scene_align_1"

var base := ""
var _pass := 0
var _fail := 0

func _initialize() -> void:
	base = OS.get_environment("E2E_BASE")
	if base.is_empty():
		print("=== CLOUD_PAYLOAD_ROUNDTRIP: SKIP（未设置 E2E_BASE，需要隔离后端）===")
		quit(0)
		return
	call_deferred("_run")

func _check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("[PASS] ", name, ("  " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("[FAIL] ", name, "  ", detail)

func _http(method: String, path: String, token: String, body: Variant = null) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = 10.0
	root.add_child(req)
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	var data := "" if body == null else JSON.stringify(body)
	var err := req.request(base + path, headers, HTTPClient.METHOD_GET if method == "GET" else HTTPClient.METHOD_POST, data)
	if err != OK:
		req.queue_free()
		return {"code": -1, "raw": "", "data": {}}
	var res: Array = await req.request_completed
	req.queue_free()
	var code: int = res[1]
	var raw: String = (res[3] as PackedByteArray).get_string_from_utf8()
	var parsed = JSON.parse_string(raw)
	return {"code": code, "raw": raw, "data": parsed if parsed is Dictionary else {}}

func _run() -> void:
	var sm = root.get_node_or_null("SaveManager")
	var api = root.get_node_or_null("APIManager")
	var auth = root.get_node_or_null("AuthManager")
	var gm = root.get_node_or_null("GameManager")
	if sm == null or api == null or auth == null or gm == null:
		print("[FAIL] 缺少 autoload 节点")
		_fail += 1
		quit(1)
		return

	# 注册一个隔离后端的测试账号（只写 /tmp 隔离库）
	var uniq := "%d_%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec() % 100000]
	var email := "payload_align_%s@example.com" % uniq
	var uname := "payload_align_" + uniq
	var reg := await _http("POST", "/api/auth/register", "", {"username": uname, "email": email, "password": "Probe#2026"})
	if int(reg.get("code", 0)) != 201 and int(reg.get("code", 0)) != 200:
		print("[FAIL] 隔离后端注册失败 code=", reg.get("code"), " raw=", str(reg.get("raw", "")).substr(0, 200))
		_fail += 1
		quit(1)
		return
	var token := str(reg.get("data", {}).get("token", ""))
	var uid := str(reg.get("data", {}).get("user", {}).get("id", ""))
	_check(token != "" and uid != "", "A0 隔离后端注册拿到 token/user id", uid)

	# 客户端身份与隔离后端
	api.base_url = base
	api.auth_token = token
	api.guest_id = ""
	api.is_online = true
	api.max_retries = 0
	api.retry_delay_scale = 0.01
	api.pending_requests.clear()
	api._save_pending_queue()
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": uid, "username": uname}
	auth.session_token = token
	gm.is_guest = false
	gm.current_case_id = CASE_ID
	gm.current_scene_id = SCENE_ID
	gm.current_slot = 0
	sm._capacity_free_override = -1
	sm._tab_lock_state_override = ""
	sm._fault_inject = ""
	sm.clear_pending_cloud_deletes()
	sm.clear_slot_local(0)
	sm.clear_slot_local(1)
	sm.clear_slot_local(2)

	# A. 真实上传（seal → POST）
	var saved: Dictionary = await sm.save_game()
	_check(str(saved.get("status", "")) == sm.STATUS_SYNCED, "A1 save_game 上传成功 synced", str(saved.get("status", "")))
	var local_main: Dictionary = sm._read_slot_json(sm.slot_path(0))
	var local_ts = local_main.get("timestamp", 0)
	_check(local_ts == floor(local_ts), "A2 客户端 payload timestamp 为整数秒", str(local_ts))

	# B/C. 原始 GET（不经客户端解析）
	var got := await _http("GET", "/api/saves/slot/0", token)
	_check(int(got.get("code", 0)) == 200, "B1 GET /api/saves/slot/0 200", str(got.get("code", 0)))
	var raw: Dictionary = got.get("data", {}).get("save", {})
	_check(raw.has("_meta") and raw["_meta"] is Dictionary, "C1 响应带服务端信封 _meta")
	_check(not raw.has("id") and not raw.has("user_id") and not raw.has("updated_at"),
		"C2 信封字段不再平铺进 payload 顶层", str(raw.keys().slice(0, 12)))
	_check(str(raw.get("scene_id", "")) == SCENE_ID and str(raw.get("case_id", "")) == CASE_ID,
		"B2 payload 字段完整（scene_id/case_id 原样）", "%s/%s" % [str(raw.get("scene_id", "")), str(raw.get("case_id", ""))])
	var payload: Dictionary = raw.duplicate(true)
	payload.erase("_meta")
	_check(str(payload.get("checksum", "")) != "", "B3 响应 payload 保留客户端 checksum")
	_check(sm.verify_payload_checksum(payload), "A3 去 _meta 后 verify_payload_checksum 直接通过（不走兜底）")
	_check(payload.get("timestamp", null) == local_ts, "B4 timestamp 往返一致", "%s vs %s" % [str(payload.get("timestamp", "")), str(local_ts)])
	_check(str(got.get("raw", "")).find("\"timestamp\":%d" % int(local_ts)) >= 0,
		"B5 服务端 JSON 文本里 timestamp 是整数（无小数点）")
	var meta: Dictionary = raw.get("_meta", {})
	_check(str(meta.get("id", "")) != "" and str(meta.get("updated_at", "")) != "",
		"C3 _meta 带 id/updated_at", str(meta.get("updated_at", "")))
	_check(int(meta.get("slot", -1)) == 0 and int(meta.get("timestamp", -1)) == int(local_ts),
		"C4 _meta.slot/_meta.timestamp 与 payload 对齐", str(meta))
	# 与本地那份 payload 逐字段比对（除 server_updated_at/local_dirty 这类本地字段外应一致）
	var payload_scene_ok := str(payload.get("scene_id", "")) == str(local_main.get("scene_id", "")) \
		and str(payload.get("case_id", "")) == str(local_main.get("case_id", ""))
	_check(payload_scene_ok, "B6 云端 payload 与本地主档关键字段一致")

	# D. 客户端走新形状恢复
	sm.clear_slot_local(0)
	sm.last_checksum_error = ""
	sm.last_restore_persisted = true
	var ok_load: bool = await sm.load_slot(0)
	_check(ok_load, "D1 本地清空后从云端拉回成功")
	_check(str(gm.current_scene_id) == SCENE_ID and str(gm.current_case_id) == CASE_ID,
		"D2 恢复后的进度与云端一致", "%s/%s" % [str(gm.current_case_id), str(gm.current_scene_id)])
	_check(str(sm.last_checksum_error) == "", "D3 恢复过程未报校验和不匹配", str(sm.last_checksum_error))
	_check(sm.last_restore_persisted, "D4 恢复已落盘", str(sm.last_restore_warning))
	var restored_local: Dictionary = sm._read_slot_json(sm.slot_path(0))
	_check(not restored_local.has("_meta"), "D5 本地文件不含服务端信封 _meta")
	_check(str(restored_local.get("server_updated_at", "")) == str(meta.get("updated_at", "")),
		"D6 server_updated_at 取自 _meta.updated_at", str(restored_local.get("server_updated_at", "")))
	_check(sm.verify_payload_checksum(restored_local), "D7 落盘后的本地主档校验和有效")

	# E. 旧形状兼容（信封平铺顶层）：严格校验失败，但兜底放行
	var legacy: Dictionary = payload.duplicate(true)
	legacy["id"] = str(meta.get("id", ""))
	legacy["user_id"] = uid
	legacy["updated_at"] = str(meta.get("updated_at", ""))
	_check(not sm.verify_payload_checksum(legacy), "E1 旧形状（信封平铺顶层）严格校验不通过")
	sm.last_checksum_error = ""
	_check(not sm._cloud_payload_corrupt(0, legacy), "E2 旧形状走 _cloud_payload_corrupt 兜底仍放行")
	var split: Dictionary = sm._split_cloud_save(legacy)
	_check(not split.get("payload", {}).has("updated_at") and str(split.get("meta", {}).get("updated_at", "")) != "",
		"E3 _split_cloud_save 把旧形状信封剥到 meta")
	_check(sm.verify_payload_checksum(split.get("payload", {})), "E4 旧形状剥信封后校验和通过")

	# 清理：删掉隔离后端上的这份存档 + 本地档
	await _http("DELETE", "/api/saves/slot/0", token)
	sm.clear_slot_local(0)
	api.auth_token = ""
	api.is_online = false
	api.pending_requests.clear()
	api._save_pending_queue()
	auth.current_auth_state = auth.AuthState.GUEST
	auth.user_data = {}
	gm.current_case_id = ""
	gm.current_scene_id = ""

	print("=== CLOUD_PAYLOAD_ROUNDTRIP: pass=%d fail=%d ===" % [_pass, _fail])
	print("CLOUD_PAYLOAD_ROUNDTRIP_OK" if _fail == 0 else "CLOUD_PAYLOAD_ROUNDTRIP_FAILED")
	quit(0 if _fail == 0 else 1)
