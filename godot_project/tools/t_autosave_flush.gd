extends SceneTree

## 探针：auto_save_enabled 接上自动存档 + Web 切后台/退出前兜底保存。
## 全程指向 tools/mock_backend.py，不触真实后端、不写生产库。
##
## 用法：
##   python3 godot_project/tools/mock_backend.py 5399 &
##   MOCK_URL=http://127.0.0.1:5399 godot --headless --path godot_project \
##     --script res://tools/t_autosave_flush.gd
##
## 覆盖：定时器/信号触发、60s 节流、进度未变不写、开关关闭跳过、游客静默不弹窗不写盘、
##       web_flush_save 非 Web 下仍本地落盘、退出前保存 + 读回进度、进度指纹稳定。

const MOCK_USER_ID := "mock_user_auto"
const T1 := 1766000060000          # mock 服务端基线时间（毫秒）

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

func _uploads() -> int:
	var st: Dictionary = await _http(HTTPClient.METHOD_GET, mock + "/mock/state")
	return int((st.get("data", {}) as Dictionary).get("uploads", []).size())

## 等自动存档协程跑完（auto_save 是 async，信号/定时器回调里不 await）
func _wait_idle(sm, max_ms: int = 4000) -> void:
	var start := Time.get_ticks_msec()
	while sm._auto_save_running and Time.get_ticks_msec() - start < max_ms:
		await process_frame
	# 协程可能在 _auto_save_running 置位前还在 await 网络：再让出若干帧
	for i in 5:
		await process_frame

func _run() -> void:
	mock = OS.get_environment("MOCK_URL")
	if mock.is_empty():
		mock = "http://127.0.0.1:5399"
	var api = root.get_node_or_null("APIManager")
	var auth = root.get_node_or_null("AuthManager")
	var gm = root.get_node_or_null("GameManager")
	var sm = root.get_node_or_null("SaveManager")
	var settings = root.get_node_or_null("SettingsManager")
	var bus = root.get_node_or_null("SystemEventBus")
	if api == null or auth == null or gm == null or sm == null or settings == null or bus == null:
		print("[FAIL] 缺少 autoload")
		_fail += 1
		quit(1)
		return

	var orig_auto: bool = bool(settings.get_setting("auto_save_enabled"))
	settings.set_setting("auto_save_enabled", true)

	# 身份：已登录账号（只设内存态，不发信号，避免登录链路的隐式同步干扰用例）
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": MOCK_USER_ID, "username": "mockAuto", "email": "mockauto@example.com"}
	auth.session_token = "mock-token-auto"
	api.base_url = mock
	api.auth_token = "mock-token-auto"
	api.is_online = true
	api.guest_id = ""
	# 停掉后台连通性探针：否则它在用例中途探测成功会触发 connectivity_changed(true)
	# → SaveManager._on_connectivity_changed → flush_pending/sync_from_server 额外上传，上传计数抖动
	if api._probe_timer != null:
		api._probe_timer.stop()
	gm.current_case_id = "case_auto"
	gm.current_scene_id = "scene1"
	gm.current_slot = 0
	gm.is_guest = false

	# 等 APIManager 启动期健康探测（失败后 5s 会重试一次）跑完：否则重试命中 mock 会把 is_online
	# 翻成 true → connectivity_changed(true) → SaveManager._on_connectivity_changed 的
	# flush_pending/sync_from_server 额外上传，上传计数在用例中途抖动。
	await create_timer(6.5).timeout
	api.is_online = true
	for i in 3:
		sm.clear_slot_local(i)
	await _http(HTTPClient.METHOD_POST, mock + "/mock/reset", {"cloud": {}, "server_now_ms": T1})
	sm._last_auto_save_at = 0
	sm._last_auto_save_sig = ""

	var health: Dictionary = await _http(HTTPClient.METHOD_GET, mock + "/api/health")
	_check(int(health.get("code", 0)) == 200, "mock 后端可用", str(health.get("code", -1)))

	# ---------- A：定时器已接上（30s 巡检 + autostart） ----------
	_check(sm._auto_save_timer != null, "A1 自动存档定时器已创建")
	if sm._auto_save_timer != null:
		_check(is_equal_approx(sm._auto_save_timer.wait_time, 30.0), "A2 巡检间隔 30s", str(sm._auto_save_timer.wait_time))
		# autostart 进入树启动后会被引擎自动置回 false，故用 is_stopped()/time_left 判定
		_check(not sm._auto_save_timer.is_stopped() and sm._auto_save_timer.time_left > 0.0, "A3 autostart 已启动", "time_left=" + str(sm._auto_save_timer.time_left))
		sm._auto_save_timer.stop()   # 停掉真实计时，改用 timeout.emit() 确定性触发

	# ---------- B：定时器触发 → 首次自动存档写盘 + 上传 ----------
	sm._last_auto_save_at = 0
	sm._last_auto_save_sig = ""
	sm._auto_save_timer.timeout.emit()
	await _wait_idle(sm)
	var f: Dictionary = _read_json(sm.slot_path(0))
	var up := await _uploads()
	_check(up == 1, "B1 定时器触发自动存档：上传 1 次", str(up))
	_check(str(f.get("case_id", "")) == "case_auto" and str(f.get("scene_id", "")) == "scene1", "B2 本地槽位已落盘", str(f.get("case_id", "")) + "/" + str(f.get("scene_id", "")))
	_check(str(f.get("server_updated_at", "")) != "" and not bool(f.get("local_dirty", true)), "B3 自动存档同步成功（回填服务端时间）", str(f.get("server_updated_at", "")))
	var saved_at_1: int = sm._last_auto_save_at
	_check(saved_at_1 > 0, "B4 记录节流时间戳", str(saved_at_1))
	var sig_b: String = sm._last_auto_save_sig
	_check(not sig_b.is_empty(), "B5 记录进度指纹", sig_b.substr(0, 12))

	# ---------- C：60s 内再次触发（进度有变）→ 被节流，不写盘 ----------
	gm.current_scene_id = "scene2"
	var r: Dictionary = await sm.auto_save("probe")
	_check(bool(r.get("skipped", false)) and str(r.get("reason", "")) == "throttled", "C1 60s 内触发被节流", str(r.get("reason", "")))
	up = await _uploads()
	_check(up == 1, "C2 节流期间不写云端", str(up))
	f = _read_json(sm.slot_path(0))
	_check(str(f.get("scene_id", "")) == "scene1", "C3 节流期间不写本地（仍是 scene1）", str(f.get("scene_id", "")))

	# ---------- D：节流窗口过后、进度确有变化（scene2）→ 写盘 ----------
	sm._last_auto_save_at -= 61
	r = await sm.auto_save("probe")
	_check(not bool(r.get("skipped", false)) and str(r.get("status", "")) == "synced", "D1 窗口过后进度变化 → 自动存档 synced", str(r.get("status", r.get("reason", ""))))
	up = await _uploads()
	_check(up == 2, "D2 上传次数 2", str(up))
	f = _read_json(sm.slot_path(0))
	_check(str(f.get("scene_id", "")) == "scene2", "D3 新进度已落盘", str(f.get("scene_id", "")))
	_check(sm._progress_signature() != sig_b, "D4 进度指纹随进度变化")
	_check(sm._last_auto_save_at > saved_at_1 - 61, "D5 节流时间戳刷新", str(sm._last_auto_save_at))

	# ---------- E：节流窗口过后但进度未变 → 不写（本地/云端都不动） ----------
	var text_e := _file_text(sm.slot_path(0))
	sm._last_auto_save_at -= 61
	r = await sm.auto_save("probe")
	_check(bool(r.get("skipped", false)) and str(r.get("reason", "")) == "unchanged", "E1 窗口过后进度未变 → 跳过", str(r.get("reason", "")))
	up = await _uploads()
	_check(up == 2, "E2 进度未变不写云端", str(up))
	_check(_file_text(sm.slot_path(0)) == text_e, "E3 进度未变不写本地文件")

	# ---------- F：auto_save_enabled=false → 不自动存（本地/云端都不动） ----------
	settings.set_setting("auto_save_enabled", false)
	sm._last_auto_save_at = 0
	sm._last_auto_save_sig = ""
	gm.current_scene_id = "scene3"
	var text_before := _file_text(sm.slot_path(0))
	r = await sm.auto_save("probe")
	_check(bool(r.get("skipped", false)) and str(r.get("reason", "")) == "disabled", "F1 开关关闭：auto_save 跳过", str(r.get("reason", "")))
	var r_flush: Dictionary = sm.web_flush_save("probe")
	_check(bool(r_flush.get("skipped", false)) and str(r_flush.get("reason", "")) == "disabled", "F2 开关关闭：web_flush_save 跳过", str(r_flush.get("reason", "")))
	up = await _uploads()
	_check(up == 2, "F3 开关关闭不写云端", str(up))
	_check(_file_text(sm.slot_path(0)) == text_before, "F4 开关关闭不写本地文件")
	settings.set_setting("auto_save_enabled", true)

	# ---------- G：游客静默跳过：不写盘、不弹任何面板 ----------
	auth.current_auth_state = auth.AuthState.GUEST
	auth.user_data = {}
	auth.session_token = ""
	api.auth_token = ""
	gm.is_guest = true
	sm._last_auto_save_at = 0
	sm._last_auto_save_sig = ""
	gm.current_scene_id = "scene4"
	text_before = _file_text(sm.slot_path(0))
	var root_children_before: int = root.get_child_count()
	r = await sm.auto_save("guest_probe")
	_check(bool(r.get("skipped", false)) and str(r.get("reason", "")) == "guest", "G1 游客：auto_save 静默跳过", str(r.get("reason", "")))
	r_flush = sm.web_flush_save("guest_probe")
	_check(bool(r_flush.get("skipped", false)) and str(r_flush.get("reason", "")) == "guest", "G2 游客：web_flush_save 静默跳过", str(r_flush.get("reason", "")))
	var r_exit: Dictionary = await sm.save_before_exit()
	_check(bool(r_exit.get("skipped", false)) and str(r_exit.get("reason", "")) == "guest", "G3 游客：退出前保存跳过", str(r_exit.get("reason", "")))
	_check(sm.is_guest_blocked(), "G4 游客门禁仍由 is_guest_blocked() 统一判")
	_check(_file_text(sm.slot_path(0)) == text_before, "G5 游客不写本地存档")
	up = await _uploads()
	_check(up == 2, "G6 游客不写云端", str(up))
	_check(root.get_child_count() == root_children_before, "G7 游客自动存档不弹任何 UI（root 子节点数不变）", str(root_children_before) + "->" + str(root.get_child_count()))
	_check(sm.last_save_result.is_empty() or str(sm.last_save_result.get("status", "")) != "blocked", "G8 游客自动存档不走 notify_result 门禁提示", str(sm.last_save_result.get("status", "")))

	# 恢复登录态
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": MOCK_USER_ID, "username": "mockAuto", "email": "mockauto@example.com"}
	auth.session_token = "mock-token-auto"
	api.auth_token = "mock-token-auto"
	gm.is_guest = false

	# ---------- H：信号钩子（progress_updated / case_completed）触发自动存档 ----------
	sm._last_auto_save_at = 0
	sm._last_auto_save_sig = ""
	gm.current_scene_id = "scene4"
	bus.progress_updated.emit("case_auto", 1, 2, 0.5)
	await _wait_idle(sm)
	up = await _uploads()
	_check(up == 3, "H1 progress_updated 信号触发自动存档", str(up))
	sm._last_auto_save_at = 0
	sm._last_auto_save_sig = ""
	gm.current_scene_id = "scene5"
	var up_before_h2 := await _uploads()
	bus.case_completed.emit("case_auto", {"observation": 3.0})
	await _wait_idle(sm)
	up = await _uploads()
	# badge_system 也监听 case_completed 并落一次档，故只断言「至少 +1 且新进度已落盘」
	_check(up >= up_before_h2 + 1, "H2 case_completed 信号触发自动存档", str(up_before_h2) + "->" + str(up))
	f = _read_json(sm.slot_path(0))
	_check(str(f.get("scene_id", "")) == "scene5", "H3 case_completed 后新进度已落盘", str(f.get("scene_id", "")))

	# ---------- I：web_flush_save 在非 Web（headless）下：本地落盘优先，上传尽力而为 ----------
	var up_before_i := await _uploads()
	gm.current_scene_id = "scene6"
	r_flush = sm.web_flush_save("probe")
	_check(str(r_flush.get("status", "")) == "queued", "I1 非 Web 无 keepalive 上传 → 状态 queued（本地已落盘）", str(r_flush.get("status", "")))
	_check(bool(r_flush.get("local_saved", false)), "I2 web_flush_save 本地已落盘")
	f = _read_json(sm.slot_path(0))
	_check(str(f.get("scene_id", "")) == "scene6", "I3 切后台兜底写入最新进度", str(f.get("scene_id", "")))
	_check(sm._web_flush_callback == null, "I4 非 Web 不创建 JS 回调")
	sm._install_web_exit_hooks()
	sm._install_web_exit_hooks()
	_check(sm._web_flush_callback == null, "I5 非 Web 重复调用 _install_web_exit_hooks 不报错")
	up = await _uploads()
	_check(up == up_before_i, "I6 非 Web 兜底不上传云端（不假装已同步）", str(up_before_i) + "->" + str(up))

	# ---------- J：主菜单「退出游戏」前保存（save_before_exit）→ 模拟 reload 后进度还在 ----------
	var up_before_j := await _uploads()
	gm.current_scene_id = "scene7"
	var r_exit2: Dictionary = await sm.save_before_exit()
	_check(str(r_exit2.get("status", "")) == "synced", "J1 退出前保存 synced", str(r_exit2.get("status", "")))
	up = await _uploads()
	_check(up == up_before_j + 1, "J2 退出前保存上传云端", str(up_before_j) + "->" + str(up))
	# 模拟 reload：清空内存态（含当前场景）后再读回
	gm.clear_save()
	current_scene = null
	_check(str(gm.current_case_id) == "" and str(gm.current_scene_id) == "" and not sm.has_active_progress(), "J3 清空内存态（模拟 reload）")
	var r_exit3: Dictionary = await sm.save_before_exit()
	_check(bool(r_exit3.get("skipped", false)) and str(r_exit3.get("reason", "")) == "no_progress", "J4 无活跃进度时退出前保存跳过", str(r_exit3.get("reason", "")))
	var loaded: bool = sm.load_slot(0)
	_check(loaded, "J5 reload 后读回槽位 0")
	_check(str(gm.current_case_id) == "case_auto" and str(gm.current_scene_id) == "scene7", "J6 退出前保存的进度读回一致", str(gm.current_case_id) + "/" + str(gm.current_scene_id))

	# ---------- K：进度指纹稳定性（忽略 timestamp / server_updated_at / local_dirty） ----------
	gm.current_case_id = "case_sig"
	gm.current_scene_id = "s_sig"
	var s1: String = sm._progress_signature()
	sm.last_save_timestamp = int(Time.get_unix_time_from_system()) + 12345
	var s2: String = sm._progress_signature()
	_check(not s1.is_empty() and s1 == s2, "K1 指纹不受客户端时间戳影响")
	gm.current_scene_id = "s_sig2"
	var s3: String = sm._progress_signature()
	_check(s3 != s1, "K2 进度变化指纹变化")

	# ---------- L：设置面板 auto_save_enabled 开关真的写入设置并被 auto_save 读取 ----------
	var sp = (load("res://scripts/ui/settings_panel.gd") as GDScript).new()
	root.add_child(sp)
	await process_frame
	var toggle = sp.get("_auto_save_toggle")
	_check(toggle != null and toggle is CheckButton, "L1 设置面板有自动存档开关")
	if toggle != null:
		_check(toggle.button_pressed == bool(settings.get_setting("auto_save_enabled")), "L2 开关初值 = 当前设置")
		toggle.button_pressed = false
		await process_frame
		_check(bool(settings.get_setting("auto_save_enabled")) == false, "L3 面板关掉开关 → auto_save_enabled=false 写入设置")
		sm._last_auto_save_at = 0
		sm._last_auto_save_sig = ""
		gm.current_scene_id = "scene8"
		var r_off: Dictionary = await sm.auto_save("probe")
		_check(bool(r_off.get("skipped", false)) and str(r_off.get("reason", "")) == "disabled", "L4 面板关掉开关后 auto_save 跳过", str(r_off.get("reason", "")))
		toggle.button_pressed = true
		await process_frame
		_check(bool(settings.get_setting("auto_save_enabled")) == true, "L5 重新打开开关 → auto_save_enabled=true")
		var r_on: Dictionary = await sm.auto_save("probe")
		_check(not bool(r_on.get("skipped", false)) and str(r_on.get("status", "")) == "synced", "L6 打开开关后 auto_save 恢复生效", str(r_on.get("status", r_on.get("reason", ""))))
	sp.queue_free()
	await process_frame

	# 清理本机 mock 命名空间 + 恢复设置
	for i in 3:
		sm.clear_slot_local(i)
	if sm._auto_save_timer != null:
		sm._auto_save_timer.stop()
	settings.set_setting("auto_save_enabled", orig_auto)

	print("ASSERT pass=", _pass, " fail=", _fail)
	if _fail == 0:
		print("AUTOSAVE_FLUSH_OK — 自动存档接上开关+节流+游客静默；切后台/退出前兜底保存落盘")
	quit(0 if _fail == 0 else 1)
