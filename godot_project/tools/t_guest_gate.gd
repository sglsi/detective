extends SceneTree

## 回归：游客存档规则收口 + 注册后进度无损接续
##   P0-1 游客保存门禁（一处收口，不写盘不上传）
##   P0-2 统一游客提示（带「立即注册」入口，转场只提示一次）
##   P0-3 游客读档不给档（历史 guest 残留也不可见）
##   P0-5 游戏内注册后本局进度无损接续（落到新账号命名空间，逐字段一致）
## 用法：godot --headless --script res://tools/t_guest_gate.gd

const PROBE_USER_ID := "probe_guest_gate_user"
## 探针种下的假 guest 档标记：收尾时按此标记无条件清理，绝不留下痕迹、也不误删真实档
const PROBE_PLANT_MARK := "__probe_planted_guest_save__"

var failures: Array = []
var _restore_guest_slot_text := ""
var _guest_slot_existed := false
var _created_paths: Array[String] = []

func _check(ok: bool, name: String, detail: String = "") -> void:
	if ok:
		print("[PASS] ", name, (" " + detail) if detail != "" else "")
	else:
		failures.append(name + ((" " + detail) if detail != "" else ""))
		print("[FAIL] ", name, " ", detail)

func _initialize() -> void:
	call_deferred("_run")

func _count_named(node: Node, target: String) -> int:
	var n := 0
	if node.name == target:
		n += 1
	for c in node.get_children():
		n += _count_named(c, target)
	return n

func _purge_probe_namespace(sm) -> void:
	var ns_dir: String = "user://saves/" + sm._sanitize_dir_name(PROBE_USER_ID)
	if not DirAccess.dir_exists_absolute(ns_dir):
		return
	var d := DirAccess.open(ns_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fname := d.get_next()
	while fname != "":
		if not d.current_is_dir():
			DirAccess.remove_absolute(ns_dir + "/" + fname)
		fname = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(ns_dir)

## 线索 id 集合（排序后比较，避免顺序差异造成假不一致）
func _sorted_ids(source) -> Array:
	var out: Array = []
	if source is Dictionary:
		for k in source.keys():
			out.append(str(k))
	elif source is Array:
		for e in source:
			if e is Dictionary:
				out.append(str(e.get("id", "")))
			else:
				out.append(str(e))
	out.sort()
	return out

func _mem_snapshot() -> Dictionary:
	var gm = root.get_node_or_null("GameManager")
	var cs = root.get_node_or_null("ClueSystem")
	var star = root.get_node_or_null("StarRatingSystem")
	var kb = root.get_node_or_null("KnowledgeBaseSystem")
	return {
		"case_id": gm.current_case_id,
		"scene_id": gm.current_scene_id,
		"clue_count": cs.clue_count,
		"clue_ids": _sorted_ids(cs.get_collected_ids("")),
		"clue_state_ids": _sorted_ids(cs.get_clue_states().keys()),
		"observation_score": star.observation_score,
		"reasoning_score": star.reasoning_score,
		"insight_score": star.insight_score,
		"kb_notes": kb.get_notes().size(),
		"wall": cs.case_wall_state.duplicate(true),
	}

func _run() -> void:
	await process_frame

	var sm = root.get_node_or_null("SaveManager")
	var gm = root.get_node_or_null("GameManager")
	var auth = root.get_node_or_null("AuthManager")
	var ui = root.get_node_or_null("UIManager")
	var cs = root.get_node_or_null("ClueSystem")
	var star = root.get_node_or_null("StarRatingSystem")
	var kb = root.get_node_or_null("KnowledgeBaseSystem")
	if sm == null or gm == null or auth == null or ui == null or cs == null or star == null or kb == null:
		print("[FATAL] autoload 缺失")
		quit(1)
		return

	# 防呆：本探针不测网络，强制指向不可达地址并清空身份，避免误连开发/真实后端写库
	var api = root.get_node_or_null("APIManager")
	if api != null:
		api.base_url = "http://127.0.0.1:1"
		api.is_online = false
		api.auth_token = ""
		api.guest_id = ""
		api.pending_requests.clear()

	# ---------- 0) 基线 ----------
	_check(auth.is_guest(), "基线：会话处于游客状态")
	_check(sm.is_guest_blocked(), "门禁判据与 AuthManager 同源（is_guest）")

	# 探针自身命名空间复位（可重复执行）
	_purge_probe_namespace(sm)

	# 造一份「游客在玩」的内存进度。
	# 线索走探针场景的 plant_playing_progress()（真实 .tres id + ClueSystem 公开 API），
	# 保证 clue_count / collected_clues / case_wall_state 都非零且真的会进 _build_save_data() 的 payload。
	var stub = load("res://tools/probe_guest_scene.gd").new()
	stub.name = "ProbeGuestScene"
	root.add_child(stub)
	current_scene = stub
	gm.current_case_id = "case_blood_letter"
	gm.current_scene_id = "scene1"
	stub.plant_playing_progress()
	star.observation_score = 3
	star.reasoning_score = 2
	star.insight_score = 1
	kb.notes.clear()
	kb.notes.append({"entry_id": "kb_probe_1", "text": "探针笔记一"})
	kb.notes.append({"entry_id": "kb_probe_2", "text": "探针笔记二"})

	# 防空转前置自证：这些字段若为 0/空，后面「一致」类断言等于没验
	_check(cs.clue_count > 0, "游客内存线索数非零（防空 vs 空空转）", "clue_count=" + str(cs.clue_count))
	_check(cs.get_collected_ids("").size() > 0, "游客内存已收集线索 id 非零",
		"ids=" + str(_sorted_ids(cs.get_collected_ids(""))))
	_check(not cs.case_wall_state.is_empty(), "游客内存推理墙状态非空")

	var guest_slot_path: String = sm.slot_path(0)
	_check(guest_slot_path.contains("saves/guest/"), "游客命名空间为 guest", guest_slot_path)
	# 保护开发环境已有的 guest 档：探针若覆盖，收尾必须还原（不迁移、不删除）
	_guest_slot_existed = FileAccess.file_exists(guest_slot_path)
	if _guest_slot_existed:
		var rf = FileAccess.open(guest_slot_path, FileAccess.READ)
		if rf:
			_restore_guest_slot_text = rf.get_as_text()
			rf.close()

	# ---------- 1) P0-1 游客保存被拦 ----------
	var res: Dictionary = await sm.save_to_slot(0)
	_check(str(res.get("status", "")) == sm.STATUS_BLOCKED, "游客 save_to_slot → blocked", str(res))
	_check(str(res.get("message", "")) == sm.GUEST_BLOCKED_TEXT, "游客被拦文案统一", str(res.get("message", "")))
	_check(not res.get("local_saved", true), "游客被拦：local_saved=false")
	_check(not FileAccess.file_exists(guest_slot_path) or _guest_slot_existed,
		"游客挡在写盘之前（未产生新 slot 文件）")

	var res2: Dictionary = await sm.save_game()
	_check(str(res2.get("status", "")) == sm.STATUS_BLOCKED, "游客 save_game() 同样被拦", str(res2))

	# 1b) 静默调用方（徽章落盘）被拦时必须静默：不弹提示、不刷错误日志
	var badge = root.get_node_or_null("BadgeSystem")
	if badge != null and badge.has_method("_persist"):
		badge._persist()
		await process_frame
		_check(_count_named(root, "GuestSavePrompt") == 0,
			"徽章落盘被门禁拦下时静默（不弹游客提示）", "prompt=" + str(_count_named(root, "GuestSavePrompt")))

	# ---------- 2) P0-3 游客读档不给档 ----------
	var planted := false
	if not _guest_slot_existed:
		# 模拟历史 guest 残留（只在原本没有档时种，避免破坏真实档）
		DirAccess.make_dir_recursive_absolute("user://saves/guest")
		var wf = FileAccess.open(guest_slot_path, FileAccess.WRITE)
		if wf:
			wf.store_string(JSON.stringify({"case_id": PROBE_PLANT_MARK, "scene_id": "scene4", "timestamp": 1, "clue_ids": []}))
			wf.close()
			planted = true
			_check(FileAccess.file_exists(guest_slot_path), "已种入历史 guest 残留档用于验证不可见")
	_check(not sm.get_slot_meta(0).get("exists", false), "游客 get_slot_meta 恒为不存在")
	_check(not sm.has_any_save(), "游客 has_any_save 为 false（主菜单不展示存档面板）")
	_check(sm.get_slot_list_sorted().is_empty(), "游客读档列表为空")
	_check((await sm.load_slot(0)) == false, "游客 load_slot 直接返回 false")
	var sync_res: Dictionary = await sm.sync_from_server(true)
	_check(bool(sync_res.get("skipped", false)), "游客 sync_from_server 直接跳过（云链路关闭）")

	# ---------- 3) P0-2 统一提示 + 只提示一次 ----------
	ui.show_guest_save_prompt("", true)
	ui.show_guest_save_prompt("", true)
	var prompt_count := _count_named(root, "GuestSavePrompt")
	_check(prompt_count == 1, "游客转场提示整局只弹一次（两次调用只剩 1 个面板）", "count=" + str(prompt_count))
	var prompt = _find_named(root, "GuestSavePrompt")
	_check(prompt != null, "提示面板已创建")
	if prompt != null:
		_check(prompt is CanvasLayer and prompt.layer >= 128, "提示面板在 CanvasLayer 高层（不被 HUD 遮挡）", "layer=" + str(prompt.layer))
		prompt.queue_free()

	# ---------- 4) P0-5 注册后进度无损接续 ----------
	# current_scene 已在基线阶段切到探针假场景（它持有非零线索进度）
	current_scene = stub
	var before := _mem_snapshot()

	var panel = (load("res://scripts/ui/auth_panel.gd") as GDScript).new()
	root.add_child(panel)
	# 等价于 AuthManager._on_registration_success 的关键置位（不写 session 文件，避免污染开发环境）
	auth.current_auth_state = auth.AuthState.REGISTERED
	auth.user_data = {"id": PROBE_USER_ID, "username": "probe"}
	gm.is_guest = false
	_check(not sm.is_guest_blocked(), "注册后门禁放开")

	await panel._finish_auth("register", "probe")

	var slot := int(sm.last_save_slot)
	var expect_path: String = sm.slot_path(slot)
	_check(not expect_path.contains("saves/guest/"), "接续存档落在新账号命名空间（非 guest）", expect_path)
	_check(FileAccess.file_exists(expect_path), "接续存档文件已生成", expect_path)
	if FileAccess.file_exists(expect_path):
		_created_paths.append(expect_path)
		var f = FileAccess.open(expect_path, FileAccess.READ)
		var payload = JSON.parse_string(f.get_as_text())
		f.close()
		if payload is Dictionary:
			_check(str(payload.get("case_id", "")) == str(before.case_id), "current_case_id 一致", str(payload.get("case_id", "")))
			_check(str(payload.get("scene_id", "")) == str(before.scene_id) and str(before.scene_id) != "",
				"scene_state.scene_id 一致且非空", str(payload.get("scene_id", "")))
			_check(int(payload.get("clue_count", -1)) == int(before.clue_count) and int(before.clue_count) > 0,
				"线索数量一致且非零（clue_count）",
				"存档=" + str(payload.get("clue_count", -1)) + " 内存=" + str(before.clue_count))
			var saved_collected := _sorted_ids(payload.get("collected_clues", []))
			_check(saved_collected == before.clue_ids and saved_collected.size() > 0,
				"线索 id 集合逐个一致（collected_clues）",
				"存档=" + str(saved_collected) + " 内存=" + str(before.clue_ids))
			var saved_states := _sorted_ids(payload.get("clue_states", {}))
			_check(saved_states == before.clue_state_ids and saved_states.size() > 0,
				"线索发现态 id 集合逐个一致（clue_states）",
				"存档=" + str(saved_states) + " 内存=" + str(before.clue_state_ids))
			_check(int(before.observation_score) > 0 and int(before.reasoning_score) > 0
				and int(before.insight_score) > 0, "三维星级前置非零（防 0 vs 0 空转）",
				str(before.observation_score) + "/" + str(before.reasoning_score) + "/" + str(before.insight_score))
			_check(int(payload.get("observation_score", -1)) == int(before.observation_score)
				and int(payload.get("reasoning_score", -1)) == int(before.reasoning_score)
				and int(payload.get("insight_score", -1)) == int(before.insight_score),
				"三维星级一致", str(payload.get("observation_score", -1)) + "/" + str(payload.get("reasoning_score", -1)) + "/" + str(payload.get("insight_score", -1)))
			var notes: Array = payload.get("kb_notes", [])
			_check(int(before.kb_notes) > 0, "KB 笔记前置非零（防 0 vs 0 空转）", "内存=" + str(before.kb_notes))
			_check(notes.size() == int(before.kb_notes), "KB 笔记条数一致", str(notes.size()) + " vs " + str(before.kb_notes))
			var wall_json := JSON.stringify(before.wall)
			var wall_roundtrip := JSON.stringify(JSON.parse_string(wall_json))
			_check(not (before.wall as Dictionary).is_empty()
				and JSON.stringify(payload.get("case_wall_state", {})) == wall_roundtrip, "推理墙状态一致（非空）",
				"存档=" + JSON.stringify(payload.get("case_wall_state", {})) + " 内存=" + wall_roundtrip)
			_check(not bool(payload.get("is_guest", true)), "存档内 is_guest=false")
			_check(str(sm.last_save_result.get("status", "")) == sm.STATUS_QUEUED,
				"离线注册：只存本机并如实回报 queued（不假装云端已同步）", str(sm.last_save_result))
		else:
			_check(false, "接续存档可解析为 JSON")

	# 4b) 注册后再次保存可继续写（同一命名空间；强制只存本机，探针不触网写库）
	sm.local_only_once = true
	await stub._do_save()
	var after_meta: Dictionary = sm.get_slot_meta(sm.last_save_slot)
	_check(after_meta.get("exists", false), "注册后再次保存，存档在列表中可见")
	_check(sm.last_save_result.get("status", "") != sm.STATUS_BLOCKED, "注册后保存不再被门禁拦下",
		str(sm.last_save_result))

	# 4c) 无 _do_save 的场景（主菜单）注册：跳过接续，不报错、不写档
	var prev_result := str(sm.last_save_result.get("status", ""))
	var plain = Control.new()
	plain.name = "ProbePlainScene"
	root.add_child(plain)
	current_scene = plain
	var panel2 = (load("res://scripts/ui/auth_panel.gd") as GDScript).new()
	root.add_child(panel2)
	await panel2._finish_auth("register", "probe")
	_check(str(sm.last_save_result.get("status", "")) == prev_result, "主菜单注册（无 _do_save）不触发接续保存，也不报错")

	# ---------- 5) 真实场景验收（scene1）：游客保存 → 带注册入口的提示 → 注册 → 进度自动进账号 ----------
	# 回到游客身份，并用真实场景（而不是探针假场景）再走一遍主链路
	auth.current_auth_state = auth.AuthState.GUEST
	auth.user_data = {}
	gm.is_guest = true
	# 清掉前面阶段留下的内存态，让 scene1 以全新开局进入（否则 _restore_saved_state 会去恢复一个不存在的场景）
	gm.scene_state = {}
	gm.current_case_id = ""
	gm.current_scene_id = ""
	_purge_probe_namespace(sm)
	var packed = load("res://scenes/scene1.tscn")
	_check(packed != null, "scene1.tscn 可加载")
	if packed != null:
		var s1 = packed.instantiate()
		root.add_child(s1)
		current_scene = s1
		await process_frame
		await process_frame
		_check(s1.has_method("_do_save"), "真实场景提供 _do_save() 接续钩子")
		await s1._do_save()
		await process_frame
		var p1 = s1.get_node_or_null("GuestSavePrompt")
		_check(p1 != null, "scene1 游客点保存 → 出现带「立即注册」的统一提示面板")
		if p1 != null:
			_check(p1.layer >= 128, "scene1 提示面板盖在 HUD 之上", "layer=" + str(p1.layer))
			p1._on_register()
			await process_frame
			var auth_layer = s1.get_node_or_null("AuthPanelLayer")
			_check(auth_layer != null and auth_layer.get_child_count() == 1,
				"点「立即注册」→ 场景内直接打开注册面板（无需退回主菜单）")
			if auth_layer != null and auth_layer.get_child_count() == 1:
				var ap = auth_layer.get_child(0)
				# 等价于 AuthManager 注册成功后置位
				auth.current_auth_state = auth.AuthState.REGISTERED
				auth.user_data = {"id": PROBE_USER_ID, "username": "probe"}
				gm.is_guest = false
				await ap._finish_auth("register", "probe")
				var real_path: String = sm.slot_path(int(sm.last_save_slot))
				_check(not real_path.contains("saves/guest/") and FileAccess.file_exists(real_path),
					"scene1 注册成功后本局进度自动存进新账号命名空间", real_path)
				_check(str(sm.last_save_result.get("status", "")) != sm.STATUS_BLOCKED,
					"scene1 注册后保存不再被门禁拦下", str(sm.last_save_result))
		s1.queue_free()
		await process_frame

	# ---------- 收尾：还原开发环境 ----------
	# 先认标记清掉本次（或历史残留）种下的假档，再决定是否回填真实档
	if FileAccess.file_exists(guest_slot_path):
		var cf = FileAccess.open(guest_slot_path, FileAccess.READ)
		var cur := cf.get_as_text() if cf else ""
		if cf:
			cf.close()
		if cur.contains(PROBE_PLANT_MARK):
			DirAccess.remove_absolute(guest_slot_path)
			planted = false
	if _guest_slot_existed and _restore_guest_slot_text != "" and not _restore_guest_slot_text.contains(PROBE_PLANT_MARK) and not FileAccess.file_exists(guest_slot_path):
		var wf2 = FileAccess.open(guest_slot_path, FileAccess.WRITE)
		if wf2:
			wf2.store_string(_restore_guest_slot_text)
			wf2.close()
	for p in _created_paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	_purge_probe_namespace(sm)

	# 还原身份为游客
	gm.is_guest = true
	auth.current_auth_state = auth.AuthState.GUEST
	auth.user_data = {}
	gm.current_case_id = ""
	gm.current_scene_id = ""
	cs.clear_collected()
	cs.restore_clue_states({})   # 清 discovered_clues / clue_count，别把探针线索留给后续
	kb.notes.clear()
	star.observation_score = 0
	star.reasoning_score = 0
	star.insight_score = 0

	print("")
	if failures.is_empty():
		print("GUEST_GATE_OK — 游客门禁 / 提示一次 / 读档收口 / 注册接续无损 全部通过")
		quit(0)
	else:
		print("GUEST_GATE_FAIL — ", failures.size(), " 项失败: ", failures)
		quit(1)

func _find_named(node: Node, target: String) -> Node:
	if node.name == target:
		return node
	for c in node.get_children():
		var hit := _find_named(c, target)
		if hit != null:
			return hit
	return null
