extends SceneTree

## 验证「登录已有账号」的二选一分支 + 登录时序（sync_from_server 是否抢在对话框前动手）。
## 全程指向 /tmp/mock_backend.py 的 mock 后端，不触真实后端、不写生产库。
##
## 用法（每个分支一次独立进程，避免 autoload 状态互相污染）：
##   MOCK_URL=http://127.0.0.1:5399 GATE_BRANCH=cloud  \
##   CLOUD_TS=... LOCAL_TS=... godot --headless --path godot_project --script res://tools/t_probe_login_choice.gd
## GATE_BRANCH: cloud（载入云端） / local（保留当前） / cancel（稍后再说）

const MOCK_USER_ID := "mock_user_a"

var mock := ""
var branch := "cloud"
var cloud_ts := 0
var local_ts := 0
var notices: Array = []

func _initialize() -> void:
	call_deferred("_run")

# ---------- 基础设施 ----------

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

func _slot_info(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"exists": true, "readable": false}
	var text := f.get_as_text()
	f.close()
	var d = JSON.parse_string(text)
	if not d is Dictionary:
		return {"exists": true, "parse": false}
	return {"exists": true, "case_id": str(d.get("case_id", "")), "scene_id": str(d.get("scene_id", "")),
		"timestamp": int(d.get("timestamp", 0)), "slot": int(d.get("slot", -1))}

func _write_json(path: String, data: Dictionary) -> void:
	var dir := path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()

var _pass := 0
var _fail := 0

func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("[PASS] ", label, ("  " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("[FAIL] ", label, ("  " + detail) if detail != "" else "")

func _find_by_class(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for c in node.get_children():
		var hit := _find_by_class(c, cls)
		if hit != null:
			return hit
	return null

func _find_panel(node: Node) -> Node:
	if node.name == "AuthPanel":
		return node
	for c in node.get_children():
		var hit := _find_panel(c)
		if hit != null:
			return hit
	return null

func _calls(log: Array) -> Array:
	var out: Array = []
	for e in log:
		if e is Dictionary:
			var path := str(e.get("path", ""))
			if path == "/api/health":
				continue
			out.append(str(e.get("seq", 0)) + " " + str(e.get("method", "")) + " " + path)
	return out

func _cloud_map(cloud) -> Dictionary:
	var out := {}
	if cloud is Dictionary:
		for slot in cloud.keys():
			var p = cloud[slot]
			if p is Dictionary:
				out[str(slot)] = {"case_id": str(p.get("case_id", "")), "timestamp": int(p.get("timestamp", 0))}
	return out

func _snap(tag: String) -> Dictionary:
	var sm = root.get_node_or_null("SaveManager")
	var gm = root.get_node_or_null("GameManager")
	var auth = root.get_node_or_null("AuthManager")
	var st: Dictionary = await _http(HTTPClient.METHOD_GET, mock + "/mock/state")
	var mb: Dictionary = st.get("data", {})
	var ns_dir := "user://saves/" + MOCK_USER_ID + "/"
	var dlg = _find_by_class(root, "ConfirmationDialog")
	var custom_btns: Array = []
	if dlg != null:
		for b in dlg.get_children():
			if b is Button and b.name != "OK" and b.name != "Cancel":
				custom_btns.append(str(b.text))
	var snap := {
		"tag": tag,
		"mock_seq": int(mb.get("seq", -1)),
		"calls": _calls(mb.get("log", [])),
		"cloud": _cloud_map(mb.get("cloud", {})),
		"uploads": mb.get("uploads", []),
		"local_slot0": _slot_info(ns_dir + "slot_0.json"),
		"local_slot0_bak": _slot_info(ns_dir + "slot_0.bak.json"),
		"local_slot1": _slot_info(ns_dir + "slot_1.json"),
		"sync_last_time": int(sm._last_sync_time),
		"syncing": bool(sm._syncing),
		"mem_case": str(gm.current_case_id),
		"mem_scene": str(gm.current_scene_id),
		"mem_slot": int(gm.current_slot),
		"auth_state": int(auth.current_auth_state),
		"is_guest": bool(gm.is_guest),
		"dialog": dlg != null,
		"dialog_title": "" if dlg == null else str(dlg.title),
		"dialog_ok": "" if dlg == null else str(dlg.ok_button_text),
		"dialog_cancel": "" if dlg == null else str(dlg.cancel_button_text),
		"dialog_custom_buttons": custom_btns,
		"notices": notices.duplicate(),
	}
	print("SNAP ", tag, " ", JSON.stringify(snap))
	return snap

# ---------- 主流程 ----------

func _run() -> void:
	await process_frame

	mock = OS.get_environment("MOCK_URL")
	if mock.is_empty():
		mock = "http://127.0.0.1:5399"
	branch = OS.get_environment("GATE_BRANCH")
	if branch.is_empty():
		branch = "cloud"
	cloud_ts = int(OS.get_environment("CLOUD_TS"))
	local_ts = int(OS.get_environment("LOCAL_TS"))
	if cloud_ts <= 0:
		cloud_ts = int(Time.get_unix_time_from_system())
	if local_ts <= 0:
		local_ts = cloud_ts - 3600

	var sm = root.get_node_or_null("SaveManager")
	var gm = root.get_node_or_null("GameManager")
	var api = root.get_node_or_null("APIManager")
	var auth = root.get_node_or_null("AuthManager")
	var ui_bus = root.get_node_or_null("UIEventBus")
	if sm == null or gm == null or api == null or auth == null:
		print("FATAL autoload 缺失")
		quit(1)
		return

	# 记录所有玩家可见提示，便于核对「稍后再说」那句文案是否与事实相符
	if ui_bus != null:
		ui_bus.show_notification.connect(func(msg, _dur = 3.0): notices.append(str(msg)))

	# 1) 指向 mock 并上线
	api.base_url = mock
	var online: bool = await api.probe_now()
	print("MOCK online=", online, " base=", api.base_url)
	if not online:
		print("FATAL mock 后端不可达")
		quit(1)
		return

	# 2) 重设 mock 云端：槽位 0 一份「云端档」（CLOUD_EMPTY=1 → 云端没有任何存档，
	#    用于验证「登录已有账号但云端为空 → 直接保留当前进度并上传」这条分支）
	var cloud_empty := OS.get_environment("CLOUD_EMPTY") == "1"
	var reset: Dictionary = await _http(HTTPClient.METHOD_POST, mock + "/mock/reset",
		{"cloud": {}} if cloud_empty else {
		"cloud": {"0": {
			"save_version": 1, "timestamp": cloud_ts, "slot": 0,
			"case_id": "case_cloud", "scene_id": "scene_cloud_only_marker", "difficulty": 2,
			"clue_count": 5, "observation_score": 7, "reasoning_score": 6, "insight_score": 5,
			"star_chains": {}, "case_branch_log": {},
			"scene_state": {"phase": 2, "scene_id": "scene_cloud_only_marker"},
			"collected_clues": [{"id": "clue_cloud_1", "name": "云端线索", "desc": "", "correct": true,
				"source": "watson", "weight": 10, "tier": "关键"}],
			"case_wall_state": {"nodes": {"clue_cloud_1": 1}, "edges": []},
			"is_guest": false, "kb_notes": [], "kb_favorites": [],
		}},
	})
	print("MOCK reset code=", reset.get("code", -1))

	# 3) 该账号本机已有的旧档（槽位 0，时间戳比云端旧/新由 LOCAL_TS 决定）
	#    LOCAL_SLOT0=absent 时跳过：用于验证「本地缺失 → 真的从云端拉回」这条纯云端路径
	var ns := MOCK_USER_ID
	var plant_local := OS.get_environment("LOCAL_SLOT0") != "absent"
	if plant_local:
		_write_json("user://saves/" + ns + "/slot_0.json", {
			"save_version": 1, "timestamp": local_ts, "slot": 0,
			"case_id": "case_local_previous", "scene_id": "scene2", "difficulty": 1,
			"clue_count": 1, "observation_score": 1, "reasoning_score": 1, "insight_score": 1,
			"star_chains": {}, "case_branch_log": {}, "scene_state": {"phase": 1, "scene_id": "scene2"},
			"collected_clues": [{"id": "clue_local_prev_1", "name": "本机旧线索", "desc": "", "correct": true,
				"source": "watson", "weight": 10, "tier": "关键"}],
			"case_wall_state": {"nodes": {"clue_local_prev_1": 1}, "edges": []},
			"is_guest": false, "kb_notes": [], "kb_favorites": [],
		})

	# 4) 备份真机 session（登录会写它，结束后还原）
	var session_path := "user://session.json"
	var session_backup := ""
	var had_session := FileAccess.file_exists(session_path)
	if had_session:
		var sf := FileAccess.open(session_path, FileAccess.READ)
		if sf:
			session_backup = sf.get_as_text()
			sf.close()

	# 5) 本局「当前进度」在内存里（游客正在玩）：探针场景持有非零进度
	var stub = load("res://tools/probe_guest_scene.gd").new()
	stub.name = "ProbeLoginScene"
	root.add_child(stub)
	current_scene = stub
	stub.plant_playing_progress()
	gm.current_case_id = "case_local_current"
	gm.current_scene_id = "scene1"
	gm.is_guest = true
	auth.current_auth_state = auth.AuthState.GUEST
	# 关掉启动期「恢复会话 → 后台校验」的干扰：本轮只观测真实登录链路
	auth.session_token = ""
	auth._session_pending_verify = false
	api.auth_token = ""

	await _snap("before_login")

	# 6) 打开登录面板 + 真走 AuthManager.login（含 SaveManager 的 auth 变化回调）
	var panel = (load("res://scripts/ui/auth_panel.gd") as GDScript).new()
	panel.name = "AuthPanel"
	panel.set_mode("login")
	root.add_child(panel)
	await process_frame

	print("LOGIN start branch=", branch)
	await auth.login("mock@example.com", "mockpass")

	# 7) 等二选一对话框出现（或确认没有出现）
	var dlg = null
	var frames := 0
	for i in 600:
		await process_frame
		frames += 1
		dlg = _find_by_class(root, "ConfirmationDialog")
		if dlg != null:
			break
	print("DIALOG appeared=", dlg != null, " after_frames=", frames)
	var dlg_snap: Dictionary = await _snap("dialog_shown")

	# ---- 对话框弹出前必须零副作用 ----
	var posts_before := 0
	for c in dlg_snap.get("calls", []):
		if str(c).contains("POST /api/saves"):
			posts_before += 1
	var expect_local0 := "" if not plant_local else "case_local_previous"
	# CLOUD_EMPTY=1 时没有对话框、也不该有对话框：登录即保存当前进度是预期行为，
	# 这三条「对话框前零副作用」断言只在云端有档（会弹二选一）时才有意义。
	if not cloud_empty:
		_check(posts_before == 0, "对话框弹出前没有任何 POST /api/saves", "posts=" + str(posts_before))
		_check(str(dlg_snap.get("mem_case", "")) == "case_local_current",
			"对话框弹出前内存进度未被改写", "mem_case=" + str(dlg_snap.get("mem_case", "")))
		_check(str(dlg_snap.get("local_slot0", {}).get("case_id", "")) == expect_local0,
			"对话框弹出前本地槽位 0 未被改写", JSON.stringify(dlg_snap.get("local_slot0", {})))

	if dlg == null:
		print("NO_DIALOG（云端为空或登录失败，分支无法执行）")
		if cloud_empty:
			# 云端无档：不该弹二选一，应直接把本局当前进度存进账号
			for i in 240:
				await process_frame
			await create_timer(0.5).timeout
			var empty_final: Dictionary = await _snap("final")
			var ec: Array = []
			for u in empty_final.get("uploads", []):
				if u is Dictionary:
					ec.append(str(u.get("case_id", "")))
			_check(ec.has("case_local_current"), "云端为空：登录后直接上传本局当前进度", "uploads=" + str(ec))
			_check(str(empty_final.get("mem_case", "")) == "case_local_current",
				"云端为空：内存进度未被改写", "mem_case=" + str(empty_final.get("mem_case", "")))
			print("ASSERT pass=", _pass, " fail=", _fail)
			await _cleanup(session_path, had_session, session_backup, ns, stub, panel)
			quit(0 if _fail == 0 else 3)
			return
		await _cleanup(session_path, had_session, session_backup, ns, stub, panel)
		quit(2)
		return

	# 8) 执行分支
	match branch:
		"cloud":
			print("ACTION press OK 载入云端进度")
			dlg.get_ok_button().pressed.emit()
		"local":
			print("ACTION custom_action keep_local 保留当前进度")
			dlg.custom_action.emit(&"keep_local")
		"cancel":
			print("ACTION cancel 稍后再说")
			dlg.canceled.emit()
		_:
			print("UNKNOWN branch ", branch)

	# 9) 等面板关闭（_show_result_and_close 内有 1s 计时器）
	for i in 300:
		await process_frame
		if _find_panel(root) == null:
			break
	await create_timer(0.5).timeout
	var final: Dictionary = await _snap("final")

	print("RESULT branch=", branch, " mem_case=", final.get("mem_case", ""),
		" cloud=", JSON.stringify(final.get("cloud", {})),
		" uploads=", JSON.stringify(final.get("uploads", [])))

	# ---- 分支结果断言 ----
	var up_cases: Array = []
	for u in final.get("uploads", []):
		if u is Dictionary:
			up_cases.append(str(u.get("case_id", "")))
	var cloud_after: Dictionary = final.get("cloud", {})
	var cloud_slot0 := str(cloud_after.get("0", {}).get("case_id", ""))
	match branch:
		"cloud":
			var got_slot := false
			for c in final.get("calls", []):
				if str(c).contains("GET /api/saves/slot/"):
					got_slot = true
			_check(got_slot, "载入云端进度：真的发起了 GET /api/saves/slot/N", "")
			_check(str(final.get("mem_case", "")) == "case_cloud",
				"载入云端进度：内存变成云端档", "mem_case=" + str(final.get("mem_case", "")))
			_check(cloud_slot0 == "case_cloud", "载入云端进度：云端未被改写", JSON.stringify(cloud_after))
		"local":
			_check(up_cases.has("case_local_current"),
				"保留当前进度：上传的是真正的当前进度 case_local_current", "uploads=" + str(up_cases))
			_check(cloud_slot0 == "case_cloud", "保留当前进度：云端槽位 0 未被覆盖", JSON.stringify(cloud_after))
		"cancel":
			_check(cloud_after.size() == 1 and cloud_slot0 == "case_cloud",
				"稍后再说：云端未动", JSON.stringify(cloud_after))
			_check(up_cases.is_empty(), "稍后再说：没有任何上传", str(up_cases))
			_check(str(final.get("mem_case", "")) == "case_local_current",
				"稍后再说：内存进度未动", "mem_case=" + str(final.get("mem_case", "")))
			_check(str(final.get("local_slot0", {}).get("case_id", "")) == expect_local0,
				"稍后再说：本地槽位 0 未动", JSON.stringify(final.get("local_slot0", {})))
	print("ASSERT pass=", _pass, " fail=", _fail)

	await _cleanup(session_path, had_session, session_backup, ns, stub, panel)
	quit(0)

func _cleanup(session_path: String, had_session: bool, session_backup: String, ns: String, stub, panel) -> void:
	# 还原 session.json（登录写成 mock 账号，不能留给开发环境）
	if had_session and session_backup != "":
		var wf := FileAccess.open(session_path, FileAccess.WRITE)
		if wf:
			wf.store_string(session_backup)
			wf.close()
	elif FileAccess.file_exists(session_path):
		DirAccess.remove_absolute(session_path)
	# 删掉探针造的该账号本机档（含 .bak）
	var dir_path := "user://saves/" + ns
	if DirAccess.dir_exists_absolute(dir_path):
		var d := DirAccess.open(dir_path)
		if d:
			d.list_dir_begin()
			var fname := d.get_next()
			while fname != "":
				if not d.current_is_dir():
					DirAccess.remove_absolute(dir_path + "/" + fname)
				fname = d.get_next()
			d.list_dir_end()
		DirAccess.remove_absolute(dir_path)
	if is_instance_valid(stub):
		stub.queue_free()
	if is_instance_valid(panel):
		panel.queue_free()
	await process_frame
	print("CLEANUP done")
