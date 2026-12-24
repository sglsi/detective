extends SceneTree

## 存档结构性修复 P1 探针（周期重探 / 队列落盘 / 写槽备份 / 云端权威）
##
## 不登记进 run_ci.sh：需要隔离后端（3100 + /tmp 独立 SQLite）配合，且部分用例要跨进程。
## 跑法：
##   G=godot_project/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64
##   $G --headless --path godot_project --script res://tools/t_save_structural_p1.gd -- --mode=local
## mode：local（去重/上限/备份/恢复）、phase1（离线入队落盘）、restart（重启恢复+周期重探+补传）、
##       cloud（云端权威覆盖 / 本地较新上传）

var api
var sm
var gm
var mode: String = "local"
var passed: int = 0
var failed: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			mode = a.substr(7)
	call_deferred("_run")

func _run() -> void:
	api = root.get_node_or_null("APIManager")
	sm = root.get_node_or_null("SaveManager")
	gm = root.get_node_or_null("GameManager")
	if api == null or sm == null or gm == null:
		print("[P1] FATAL autoload 缺失")
		quit(1)
		return
	# 身份前提：登录态（AuthManager 默认 GUEST，游客门禁会把存档拦成 blocked）
	var auth = root.get_node_or_null("AuthManager")
	if auth:
		auth.current_auth_state = auth.AuthState.LOGGED_IN
		auth.user_data = {"id": "probe_p1_user", "username": "probe_p1"}
	api.auth_token = ""
	api.guest_id = "probe-p1-guest"
	print("[P1] mode=", mode)
	match mode:
		"phase1": await _mode_phase1()
		"restart": await _mode_restart()
		"cloud": await _mode_cloud()
		_: await _mode_local()
	print("[P1] PASS=", passed, " FAIL=", failed)
	if failed == 0:
		print("[P1] SAVE_P1_", mode.to_upper(), "_OK")
	else:
		print("[P1] FAILURES: ", failures)
	quit(0 if failed == 0 else 1)

# ============ 断言与工具 ============

func _check(cond: bool, name: String) -> void:
	if cond:
		passed += 1
		print("[P1]   ok   ", name)
	else:
		failed += 1
		failures.append(name)
		print("[P1]   FAIL ", name)

func _read_queue() -> Array:
	if not FileAccess.file_exists(api.PENDING_QUEUE_PATH):
		return []
	var f := FileAccess.open(api.PENDING_QUEUE_PATH, FileAccess.READ)
	if f == null:
		return []
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	return parsed if parsed is Array else []

func _reset_queue() -> void:
	api.pending_requests.clear()
	api._save_pending_queue()

# ============ mode=local：去重 / 上限 / 写槽备份 / 备份恢复 ============

func _mode_local() -> void:
	# --- 队列去重：同 slot 只留最后一条 ---
	_reset_queue()
	for i in 3:
		api._queue_request("upload_save", {"case_id": "case_dedupe_%d" % i, "slot": 0, "timestamp": 100 + i})
	_check(api.pending_requests.size() == 1,
		"去重：同 slot 连存 3 次只留 1 条（实际 %d）" % api.pending_requests.size())
	_check(str(api.pending_requests[0]["data"].get("case_id", "")) == "case_dedupe_2", "去重：保留最后一条内容")
	_check(_read_queue().size() == 1, "去重：结果已落盘")

	# --- 队列上限：55 条裁到 50，丢最旧 ---
	api.pending_requests.clear()
	for i in 55:
		api._queue_request("update_progress", {"case_id": "case_lim_%02d" % i, "progress": {}})
	_check(api.pending_requests.size() == 50,
		"上限：55 条裁到 50（实际 %d）" % api.pending_requests.size())
	_check(str(api.pending_requests[0]["data"].get("case_id", "")) == "case_lim_05", "上限：最旧 5 条被丢弃")
	_check(_read_queue().size() == 50, "上限：落盘队列同为 50 条")
	_reset_queue()

	# --- 写槽前备份 ---
	api.base_url = "http://127.0.0.1:3100"   # 隔离后端在本模式下不启动 → 走离线分支
	api.is_online = false
	gm.current_case_id = "case_bak_1"
	gm.current_scene_id = "scene1"
	var r1 = await sm.save_game()
	_check(str(r1.get("status", "")) == "queued", "第一次离线存档 status=queued")
	_check(FileAccess.file_exists(sm.slot_path(0)), "第一次存档主档存在")
	gm.current_case_id = "case_bak_2"
	await sm.save_game()
	var main: Dictionary = sm._read_slot_json(sm.slot_path(0))
	var bak: Dictionary = sm._read_slot_json(sm.slot_backup_path(0))
	_check(str(main.get("case_id", "")) == "case_bak_2", "主档 = 第二次内容")
	_check(str(bak.get("case_id", "")) == "case_bak_1",
		"备份 = 第一次内容（实际 %s）" % str(bak.get("case_id", "")))

	# --- 备份恢复：主档损坏 → 回退 .bak 并提示 ---
	var f := FileAccess.open(sm.slot_path(0), FileAccess.WRITE)
	f.store_string("{ not a json at all")
	f.close()
	var loaded: bool = await sm.load_slot(0)
	_check(loaded, "主档损坏后仍能读档（走备份）")
	_check(sm.last_backup_restore_message.find("已从备份恢复") >= 0,
		"提示「已从备份恢复」（实际「%s」）" % sm.last_backup_restore_message)
	_check(str(sm._read_slot_json(sm.slot_path(0)).get("case_id", "")) == "case_bak_1", "备份已回写主档自愈")

	# --- 队列文件损坏 → WARN 降级为空队列 ---
	var qf := FileAccess.open(api.PENDING_QUEUE_PATH, FileAccess.WRITE)
	qf.store_string("{ broken queue content")
	qf.close()
	api.load_pending_queue()
	_check(api.get_pending_count() == 0, "队列文件损坏 → 降级为空队列（不崩）")

	# --- clear_slot 连带删备份 ---
	sm.clear_slot_local(0)
	_check(not FileAccess.file_exists(sm.slot_path(0)) and not FileAccess.file_exists(sm.slot_backup_path(0)),
		"clear_slot 同时删除主档与备份")
	_reset_queue()

# ============ mode=phase1：离线入队并落盘（进程退出后队列文件保留） ============

func _mode_phase1() -> void:
	api.base_url = "http://127.0.0.1:3100"
	api.is_online = false
	_reset_queue()
	_check(_read_queue().is_empty(), "起始队列为空")
	gm.current_case_id = "case_p1_q"
	gm.current_scene_id = "scene1"
	var r = await sm.save_game()
	_check(str(r.get("status", "")) == "queued",
		"离线存档 status=queued（实际 %s）" % str(r.get("status", "")))
	_check(FileAccess.file_exists(api.PENDING_QUEUE_PATH), "队列已落盘 user://pending_requests.json")
	var q := _read_queue()
	var found := false
	for item in q:
		if str(item.get("type", "")) == "upload_save" \
			and str(item.get("data", {}).get("case_id", "")) == "case_p1_q":
			found = true
	_check(found, "落盘队列中的 upload_save 就是本次存档（共 %d 条）" % q.size())

# ============ mode=restart：重启后队列仍在 → 周期重探转在线 → 自动补传 ============

func _mode_restart() -> void:
	api.base_url = "http://127.0.0.1:3100"
	api.set_probe_interval(2.0)
	_check(not api.pending_requests.is_empty(),
		"重启后队列已从磁盘恢复（内存 %d 条）" % api.pending_requests.size())
	_check(_read_queue().size() >= 1, "磁盘队列文件仍在（%d 条）" % _read_queue().size())

	var waited := 0
	while waited < 45 and not api.is_online:
		await create_timer(1.0).timeout
		waited += 1
	_check(api.is_online, "离线周期重探在 %ds 内转为在线（probe_interval=2s）" % waited)
	if not api.is_online:
		return

	var waited2 := 0
	while waited2 < 20 and api.get_pending_count() > 0:
		await create_timer(0.5).timeout
		waited2 += 1
	_check(api.get_pending_count() == 0, "联网后队列自动补传清空（剩 %d 条）" % api.get_pending_count())
	_check(_read_queue().is_empty(), "补传后磁盘队列同步清空")

	var lst = await api.get_save_list()
	var saves = lst.get("data", {}).get("saves", [])
	var hit := false
	var count := 0
	if saves is Array:
		count = saves.size()
		for s in saves:
			if str(s.get("case_id", "")) == "case_p1_q":
				hit = true
	_check(hit, "隔离库出现补传的存档 case_p1_q（云端条目 %d）" % count)

# ============ mode=cloud：云端较新覆盖本地（旧本地进 .bak）；本地较新上传 ============

func _mode_cloud() -> void:
	api.base_url = "http://127.0.0.1:3100"
	var online: bool = await api.probe_now()
	_check(online, "隔离后端可连通")
	if not online:
		return
	# probe 转在线会触发一次自动同步，等它跑完再布置夹具，避免两轮同步互相打架
	await create_timer(2.0).timeout

	var now := int(Time.get_unix_time_from_system())
	# 本地槽位 2：较旧；云槽位 2：较新
	sm.clear_slot_local(2)
	sm._write_slot_file(2, {"case_id": "case_local_old", "slot": 2, "timestamp": now - 600, "scene_id": "scene1"}, false)
	var up = await api.upload_save({"case_id": "case_cloud_new", "slot": 2, "timestamp": now, "scene_id": "scene1"})
	_check(not up.get("error", true), "隔离库预置一份更新的云端存档")
	# 本地槽位 1：较新；云端没有
	sm.clear_slot_local(1)
	sm._write_slot_file(1, {"case_id": "case_local_new", "slot": 1, "timestamp": now + 600, "scene_id": "scene1"}, false)

	var res = await sm.sync_from_server(true)
	_check(not res.get("error", true), "sync_from_server(true) 成功")
	var main2: Dictionary = sm._read_slot_json(sm.slot_path(2))
	var bak2: Dictionary = sm._read_slot_json(sm.slot_backup_path(2))
	_check(str(main2.get("case_id", "")) == "case_cloud_new",
		"云端较新 → 覆盖本地（本地现为 %s）" % str(main2.get("case_id", "")))
	_check(str(bak2.get("case_id", "")) == "case_local_old",
		"被覆盖的本地旧档进了 .bak（实际 %s）" % str(bak2.get("case_id", "")))

	var lst = await api.get_save_list()
	var saves = lst.get("data", {}).get("saves", [])
	var uploaded_hit := false
	if saves is Array:
		for s in saves:
			if int(s.get("slot", -1)) == 1 and str(s.get("case_id", "")) == "case_local_new":
				uploaded_hit = true
	_check(uploaded_hit, "云端无档 + 本地有档 → 自动上传本地")
	_check(int(res.get("uploaded", 0)) >= 1, "sync 结果回报 uploaded=%d" % int(res.get("uploaded", -1)))

	sm.clear_slot_local(1)
	sm.clear_slot_local(2)
