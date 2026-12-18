extends SceneTree
## 主菜单登录回归：无活跃进度时登录，仍应自动读档（不能因登录时序修复被搞坏）。
## 场景：current_scene 是无 _do_save 的普通节点、current_case_id 为空、本机缓存为空、
## 云端槽位 0 有档 → 登录成功后应：GET /api/saves/slot/0 → 落本地缓存 → 内存载入云端档。
## 跑法（mock 后端见 tools/mock_backend.py）：
##   python3 godot_project/tools/mock_backend.py 5411 &
##   MOCK_URL=http://127.0.0.1:5411 CLOUD_TS=1797470000 \
##     GODOT --headless --path godot_project --script res://tools/t_probe_menu_login.gd
const MOCK_USER_ID := "mock_user_a"

var mock := ""
var cloud_ts := 0
var notices: Array = []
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
	var headers := PackedStringArray(["Content-Type: application/json"])
	var payload := "" if body.is_empty() else JSON.stringify(body)
	var err := http.request(url, headers, method, payload)
	if err != OK:
		http.queue_free()
		return {"error": true}
	var r = await http.request_completed
	http.queue_free()
	var text := (r[3] as PackedByteArray).get_string_from_utf8()
	var parsed = JSON.parse_string(text)
	return {"code": int(r[1]), "data": parsed if parsed != null else {}}

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	return d if d is Dictionary else {}

func _rm_dir(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var d := DirAccess.open(dir_path)
	if d != null:
		d.list_dir_begin()
		var fname := d.get_next()
		while fname != "":
			if not d.current_is_dir():
				DirAccess.remove_absolute(dir_path + "/" + fname)
			fname = d.get_next()
		d.list_dir_end()
	DirAccess.remove_absolute(dir_path)

func _run() -> void:
	await process_frame
	mock = OS.get_environment("MOCK_URL")
	if mock.is_empty():
		mock = "http://127.0.0.1:5411"
	cloud_ts = int(OS.get_environment("CLOUD_TS"))
	if cloud_ts <= 0:
		cloud_ts = int(Time.get_unix_time_from_system())

	var sm = root.get_node_or_null("SaveManager")
	var gm = root.get_node_or_null("GameManager")
	var api = root.get_node_or_null("APIManager")
	var auth = root.get_node_or_null("AuthManager")
	var ui_bus = root.get_node_or_null("UIEventBus")
	if sm == null or gm == null or api == null or auth == null:
		print("FATAL autoload 缺失")
		quit(1)
		return
	if ui_bus != null:
		ui_bus.show_notification.connect(func(msg, _dur = 3.0): notices.append(str(msg)))

	var session_path := "user://session.json"
	var had_session := FileAccess.file_exists(session_path)
	var session_backup := ""
	if had_session:
		var rf := FileAccess.open(session_path, FileAccess.READ)
		if rf != null:
			session_backup = rf.get_as_text()
			rf.close()

	api.base_url = mock
	var online: bool = await api.probe_now()
	print("MOCK online=", online, " base=", api.base_url)
	if not online:
		print("FATAL mock 后端不可达")
		quit(1)
		return

	await _http(HTTPClient.METHOD_POST, mock + "/mock/reset", {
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

	# 主菜单态：本机缓存为空（换设备/清缓存）、无活跃进度
	var ns_dir := "user://saves/" + MOCK_USER_ID
	_rm_dir(ns_dir)
	gm.current_case_id = ""
	gm.current_scene_id = ""
	gm.scene_state = {}
	gm.is_guest = true
	auth.current_auth_state = auth.AuthState.GUEST
	auth.session_token = ""
	auth._session_pending_verify = false
	api.auth_token = ""

	# current_scene 换成无 _do_save 的普通节点（= 主菜单）
	var menu := Node.new()
	menu.name = "MenuStub"
	root.add_child(menu)
	current_scene = menu

	var panel = (load("res://scripts/ui/auth_panel.gd") as GDScript).new()
	panel.name = "AuthPanel"
	panel.set_mode("login")
	root.add_child(panel)

	await auth.login("mock@example.com", "mockpass")
	for i in 240:
		await process_frame
	await create_timer(0.6).timeout

	var st: Dictionary = await _http(HTTPClient.METHOD_GET, mock + "/mock/state")
	var mb: Dictionary = st.get("data", {})
	var calls: Array = []
	var posts := 0
	for e in mb.get("log", []):
		if e is Dictionary:
			var p := str(e.get("path", ""))
			if p == "/api/health":
				continue
			calls.append(str(e.get("method", "")) + " " + p)
			if p == "/api/saves" and str(e.get("method", "")) == "POST":
				posts += 1
	var local0 := _read_json(ns_dir + "/slot_0.json")
	print("SNAP calls=", JSON.stringify(calls), " local0=", JSON.stringify(local0.get("case_id", "")),
		" mem_case=", str(gm.current_case_id), " notices=", JSON.stringify(notices))

	var fetched := false
	for c in calls:
		if str(c).contains("GET /api/saves/slot/"):
			fetched = true
	_check(fetched, "主菜单登录：从云端拉取了存档（GET /api/saves/slot/N）", JSON.stringify(calls))
	_check(str(local0.get("case_id", "")) == "case_cloud",
		"主菜单登录：云端档写回本地缓存", "local0=" + str(local0.get("case_id", "")))
	_check(str(gm.current_case_id) == "case_cloud",
		"主菜单登录：内存载入云端档", "mem_case=" + str(gm.current_case_id))
	_check(posts == 0, "主菜单登录：没有任何上传", "posts=" + str(posts))
	print("ASSERT pass=", _pass, " fail=", _fail)

	# 清理
	if had_session and session_backup != "":
		var wf := FileAccess.open(session_path, FileAccess.WRITE)
		if wf != null:
			wf.store_string(session_backup)
			wf.close()
	elif FileAccess.file_exists(session_path):
		DirAccess.remove_absolute(session_path)
	_rm_dir(ns_dir)
	panel.queue_free()
	menu.queue_free()
	await process_frame
	print("CLEANUP done")
	quit(0 if _fail == 0 else 3)
