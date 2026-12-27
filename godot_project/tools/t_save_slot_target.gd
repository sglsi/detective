extends SceneTree

# 跨槽位覆盖回归（--script 模式）
# 修复前：SaveManager.save_game() 硬写槽位 0 → 从槽位 1/2 读档继续玩时，
# 退出前保存 / 徽章持久化 / 网络恢复同步都会覆盖槽位 0 的另一条进度线。
# 本探针断言：save_game() 落到当前活跃槽位（GameManager.current_slot），
# 槽位 0 的 timestamp / case_id / 文件原文一字不变。
#
# 用法：godot --headless --path godot_project --script res://tools/t_save_slot_target.gd
# 成功哨兵：SAVE_SLOT_TARGET_OK

const NS := "slot_target_user"
const DIR := "user://saves/" + NS + "/"

var _pass := 0
var _fail := 0
var sm
var gm
var auth


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("[PASS] ", label, ("  " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("[FAIL] ", label, ("  " + detail) if detail != "" else "")


func _raw(slot: int) -> String:
	var p := DIR + "slot_%d.json" % slot
	if not FileAccess.file_exists(p):
		return ""
	return FileAccess.get_file_as_string(p)


func _meta(slot: int) -> Dictionary:
	var t := _raw(slot)
	if t.is_empty():
		return {}
	var d = JSON.parse_string(t)
	return d if d is Dictionary else {}


func _wipe_ns() -> void:
	var d := DirAccess.open(DIR)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(DIR + f)


func _run() -> void:
	sm = root.get_node_or_null("/root/SaveManager")
	gm = root.get_node_or_null("/root/GameManager")
	auth = root.get_node_or_null("/root/AuthManager")
	if sm == null or gm == null or auth == null:
		print("[FAIL] autoload 缺失")
		quit(1)
		return

	# 登录身份 + 强制只存本机（不触网、不写任何库）
	auth.current_auth_state = auth.AuthState.REGISTERED
	auth.user_data = {"id": NS, "username": "slot_target"}
	gm.is_guest = false
	# 彻底断网：清空身份（has_identity() 为假 → save_to_slot 完全跳过云端分支），
	# 并把 base_url 指到不可达地址兜底。曾因只依赖 local_only_once（一次消费）
	# 导致后续 save_game() 用设备派生的 guest_id 写进了真实库 3 行，故改为清身份。
	var api = root.get_node_or_null("/root/APIManager")
	if api:
		api.auth_token = ""
		api.guest_id = ""
		api.is_online = false
		api.base_url = "http://127.0.0.1:1"
	sm.local_only_once = true
	_wipe_ns()

	# --- 种两个槽位：slot0=case_zero(ts 1000)，slot1=case_one(ts 2000) ---
	gm.current_case_id = "case_zero"
	gm.current_scene_id = "scene1"
	gm.current_slot = 0
	sm._build_save_data()
	var p0: Dictionary = sm.save_data.duplicate(true)
	p0["case_id"] = "case_zero"
	p0["timestamp"] = 1000
	p0["slot"] = 0
	sm._write_slot_file(0, p0)

	gm.current_case_id = "case_one"
	gm.current_scene_id = "scene1"
	gm.current_slot = 1
	sm._build_save_data()
	var p1: Dictionary = sm.save_data.duplicate(true)
	p1["case_id"] = "case_one"
	p1["timestamp"] = 2000
	p1["slot"] = 1
	sm._write_slot_file(1, p1)

	var raw0_before := _raw(0)
	var m0_before := _meta(0)
	var m1_before := _meta(1)
	print("种入完成: slot0=", m0_before.get("case_id", ""), "/", m0_before.get("timestamp", 0),
		"  slot1=", m1_before.get("case_id", ""), "/", m1_before.get("timestamp", 0))

	# --- 1) 从槽位 1 读档 → 触发保存（模拟「退出前保存」） ---
	var loaded: bool = await sm.load_slot(1)
	_check(loaded, "load_slot(1) 成功")
	_check(int(gm.current_slot) == 1, "读档后 current_slot 回写为 1", "current_slot=" + str(gm.current_slot))
	_check(str(gm.current_case_id) == "case_one", "读档后 current_case_id=case_one", str(gm.current_case_id))

	var r: Dictionary = await sm.save_game()
	_check(int(sm.last_save_slot) == 1, "save_game() 写入槽位 1（退出前保存路径）", "last_save_slot=" + str(sm.last_save_slot))
	_check(bool(r.get("local_saved", false)), "save_game() 本地写入成功", str(r.get("status", "")))
	var m1_after := _meta(1)
	_check(str(m1_after.get("case_id", "")) == "case_one" and int(m1_after.get("timestamp", 0)) > 2000,
		"槽位 1 被本次保存更新", "case_id=" + str(m1_after.get("case_id", "")) + " ts=" + str(m1_after.get("timestamp", 0)))
	_check(_raw(0) == raw0_before, "槽位 0 文件原文一字未变（退出前保存）",
		"slot0 case_id=" + str(_meta(0).get("case_id", "")) + " ts=" + str(_meta(0).get("timestamp", 0)))

	# --- 2) 徽章持久化路径（BadgeSystem._persist → save_game，未 await） ---
	var bus = root.get_node_or_null("/root/SystemEventBus")
	if bus:
		bus.emit_signal("case_completed", "case_one", {})
	for i in 30:
		await process_frame
	_check(int(sm.last_save_slot) == 1, "徽章持久化写入槽位 1", "last_save_slot=" + str(sm.last_save_slot))
	_check(_raw(0) == raw0_before, "槽位 0 文件原文一字未变（徽章持久化）",
		"slot0 case_id=" + str(_meta(0).get("case_id", "")) + " ts=" + str(_meta(0).get("timestamp", 0)))
	_check(str(_meta(1).get("case_id", "")) == "case_one", "槽位 1 仍是 case_one")

	# --- 3) 新开游戏：current_slot 非法 → 回退 pick_auto_slot() ---
	gm.current_slot = -1
	gm.current_case_id = "case_new"
	var r2: Dictionary = await sm.save_game()
	_check(int(sm.last_save_slot) == 2, "current_slot 非法 → 回退 pick_auto_slot() 选到空槽 2",
		"last_save_slot=" + str(sm.last_save_slot))
	_check(_raw(0) == raw0_before, "槽位 0 文件原文一字未变（自动选槽）",
		"slot0 case_id=" + str(_meta(0).get("case_id", "")) + " ts=" + str(_meta(0).get("timestamp", 0)))
	_check(bool(r2.get("local_saved", false)), "自动选槽保存成功（本地已写）", str(r2.get("status", "")))

	# --- 4) 默认 current_slot=0（新开游戏初始态）→ 写槽位 0，与旧行为一致 ---
	gm.current_slot = 0
	gm.current_case_id = "case_zero_new"
	var r3: Dictionary = await sm.save_game()
	_check(int(sm.last_save_slot) == 0, "current_slot=0 时写槽位 0（旧行为不变）", "last_save_slot=" + str(sm.last_save_slot))
	_check(str(_meta(0).get("case_id", "")) == "case_zero_new", "槽位 0 按预期被本次新游戏覆盖",
		str(_meta(0).get("case_id", "")))

	# --- 5) 全仓调用方确认：不再有人硬写 save_to_slot(<数字>)，一律走 save_game() 按 current_slot 选槽 ---
	var hard_coded: Array = []
	var missing_go: Array = []
	var re_literal := RegEx.new()
	re_literal.compile("save_to_slot\\s*\\(\\s*\\d")
	for path in ["res://scripts/ui/settings_panel.gd", "res://scripts/ui/side_panel.gd",
			"res://autoload/badge_system.gd", "res://autoload/game_manager.gd"]:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			hard_coded.append(path + "(打不开)")
			continue
		var text := f.get_as_text()
		f.close()
		if re_literal.search(text) != null:
			hard_coded.append(path)
		if not text.contains("save_game()"):
			missing_go.append(path)
	_check(hard_coded.is_empty() and missing_go.is_empty(),
		"调用方确认：4 个调用方均走 save_game() 且无硬写 save_to_slot(数字)",
		"硬写=" + str(hard_coded) + " 未走save_game=" + str(missing_go))

	# 断网自证：全程状态里不能出现 synced
	_check(str(r.get("status", "")) != "synced" and str(r2.get("status", "")) != "synced"
		and not api.has_identity(),
		"全程零云端写入（无身份、status 均非 synced）",
		"r=" + str(r.get("status", "")) + " r2=" + str(r2.get("status", "")))
	_wipe_ns()
	print("ASSERT pass=", _pass, " fail=", _fail)
	if _fail == 0:
		print("SAVE_SLOT_TARGET_OK")
	quit(0 if _fail == 0 else 1)
