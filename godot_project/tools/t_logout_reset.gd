extends SceneTree

# 登出 / 会话失效 / 新游戏 清空内存态进度回归（--script 模式）
# 修复前：AuthManager.logout() 与 handle_auth_expired() 只清认证态，
# 星级/线索/笔记/徽章/结局/进度/时间线/工具/对话进度/地图解锁全留在内存里，
# 换号登录后「重新开始」会把上一账号的残留写进新存档。
# 本探针断言：
#   1) A 登录 → 种满进度 → logout() → 13 个 autoload 逐字段清零
#   2) B 登录 → new_game() → _build_save_data() 的 payload 里无 A 任何残留
#   3) handle_auth_expired()：主菜单（无活跃进度）清空；正在场景里玩（有活跃进度）保留，
#      随后 logout() 仍清空
#   4) 用户设置（SettingsManager 的音量 / 默认难度）不被误清
#
# 用法：godot --headless --path godot_project --script res://tools/t_logout_reset.gd
# 成功哨兵：LOGOUT_RESET_OK

const NS := "logout_reset_user"
const CLUE_IDS := ["clue_note", "clue_pill", "clue_footprint"]
const DEFAULT_TOOLS := ["magnifier", "tape", "directory", "handcuffs", "rope"]

class StubScene extends Node:
	var saves := 0
	func _do_save() -> Dictionary:
		saves += 1
		return {"error": false}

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


func _wipe_ns(sm) -> void:
	var dir: String = "user://saves/" + sm._sanitize_dir_name(NS)
	if not DirAccess.dir_exists_absolute(dir):
		return
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(dir)


## 把 A 的进度种满所有子系统（全部非零，断言前先自证，防空转）
func _plant_progress(n: Dictionary) -> void:
	var gm = n.gm
	var star = n.star
	var cs = n.cs
	var kb = n.kb
	var dp = n.dp
	var mm = n.mm
	var cm = n.cm
	var bs = n.bs
	var es = n.es
	var ps = n.ps
	var ts = n.ts
	var tools = n.tools
	var dm = n.dm

	gm.current_case_id = "case_a"
	gm.current_scene_id = "scene1"
	gm.current_slot = 1
	gm.completed_milestones = ["milestone_a"]
	gm.game_start_time = 123456
	gm.has_existing_save = true
	gm.scene_state = {"phase": 2, "clue_ids": CLUE_IDS.duplicate(), "A_MARK": true}

	star.submit_chain("chain_a", 3, 2, 1)
	star.record_branch_progress("scene1", {"ratio": 0.8, "stars": 2, "summary": "A_SUMMARY", "per_branch": []})
	star.badges = [1]
	star.competitive_score = 7

	cs.clear_collected()
	for cid in CLUE_IDS:
		cs.discover_clue(cid)
		cs.collect_clue_from_catalog(cid, "", "", true, "watson")
	var wall_nodes := {}
	for cid in CLUE_IDS:
		wall_nodes[cid] = 1
	cs.case_wall_state = {"nodes": wall_nodes, "edges": [[CLUE_IDS[0], CLUE_IDS[1]]]}

	kb.add_note("entry_a", "A_NOTE")
	kb.add_favorite("entry_a")
	dp.record_node("scene1", "node_a")
	mm.unlock_location("loc_a")
	cm.current_case = {"id": "case_a"}
	cm.case_progress = {"step": 3}
	cm.unlocked_locations = ["loc_a"]
	cm.completed_milestones = ["milestone_a"]
	bs.unlocked[1] = {"case_id": "case_a", "time": 111}
	es.restore_endings({"case_a": 2})
	ps.register_case("case_a", 5)
	ps.complete_node("case_a", "node_a")
	ts.add_entry("case_a", "A_TIMELINE", "12:00")
	tools.unlock_tool("newspaper")
	tools.select_tool("magnifier")
	dm.record_interaction()
	dm.record_wrong_inference()


## 种完后自证每个字段确实非零（防断言空转）
func _check_planted(tag: String, n: Dictionary) -> void:
	var gm = n.gm
	var star = n.star
	var cs = n.cs
	var kb = n.kb
	var dp = n.dp
	var mm = n.mm
	var cm = n.cm
	var bs = n.bs
	var es = n.es
	var ps = n.ps
	var ts = n.ts
	var tools = n.tools
	var dm = n.dm
	_check(not gm.scene_state.is_empty() and gm.current_case_id == "case_a" and gm.current_slot == 1
		and gm.completed_milestones.size() == 1 and gm.has_existing_save,
		tag + " 种入 GameManager 非零", "case=" + gm.current_case_id + " slot=" + str(gm.current_slot))
	_check(star.chains.size() == 1 and star.observation_score == 3 and star.case_branch_log.size() == 1
		and star.badges.size() == 1 and star.competitive_score == 7,
		tag + " 种入 StarRatingSystem 非零", "chains=%d obs=%d" % [star.chains.size(), star.observation_score])
	_check(cs.clue_count == 3 and cs.collected_clues.size() == 3 and not cs.case_wall_state.is_empty(),
		tag + " 种入 ClueSystem 非零", "clue_count=%d collected=%d" % [cs.clue_count, cs.collected_clues.size()])
	_check(kb.get_notes().size() == 1 and kb.get_favorites().size() == 1,
		tag + " 种入 KnowledgeBaseSystem 非零", "notes=%d fav=%d" % [kb.get_notes().size(), kb.get_favorites().size()])
	_check(not dp.progress.is_empty() and mm.unlocked_locations.size() == 1,
		tag + " 种入 DialogueProgress/MapManager 非零")
	_check(not cm.current_case.is_empty() and cm.unlocked_locations.size() == 1 and cm.completed_milestones.size() == 1,
		tag + " 种入 CaseManager 非零")
	_check(bs.unlocked.size() == 1 and es.case_endings.size() == 1 and not ps.case_nodes.is_empty()
		and ts.timeline_entries.size() == 1,
		tag + " 种入 Badge/Ending/Progress/Timeline 非零")
	_check(tools.unlocked_tools.size() == 6 and tools.selected_tool == "magnifier",
		tag + " 种入 ToolSystem 非零", "unlocked=%d" % tools.unlocked_tools.size())
	_check(dm._interactions_since_last_clue > 0 and dm._wrong_inference_count > 0,
		tag + " 种入 DifficultyManager 动态计数非零")


## 逐字段断言全部清零
func _check_cleared(tag: String, n: Dictionary) -> void:
	var gm = n.gm
	var star = n.star
	var cs = n.cs
	var kb = n.kb
	var dp = n.dp
	var mm = n.mm
	var cm = n.cm
	var bs = n.bs
	var es = n.es
	var ps = n.ps
	var ts = n.ts
	var tools = n.tools
	var dm = n.dm
	var settings = n.settings

	_check(gm.scene_state.is_empty(), tag + " GameManager.scene_state 已清")
	_check(gm.current_case_id == "" and gm.current_scene_id == "" and gm.current_slot == 0,
		tag + " GameManager case/scene/slot 已清", "case='%s' scene='%s' slot=%d" % [gm.current_case_id, gm.current_scene_id, gm.current_slot])
	_check(gm.completed_milestones.is_empty() and gm.game_start_time == 0 and gm.has_existing_save == false,
		tag + " GameManager milestones/start_time/has_existing_save 已清")
	_check(star.chains.is_empty() and star.case_branch_log.is_empty() and star.badges.is_empty()
		and star.observation_score == 0 and star.reasoning_score == 0 and star.insight_score == 0
		and star.competitive_score == 0,
		tag + " StarRatingSystem 全清", "chains=%d scores=%d/%d/%d" % [star.chains.size(), star.observation_score, star.reasoning_score, star.insight_score])
	_check(cs.collected_clues.is_empty() and cs.case_wall_state.is_empty()
		and cs.discovered_clues.is_empty() and cs.clue_count == 0,
		tag + " ClueSystem 全清", "collected=%d clue_count=%d" % [cs.collected_clues.size(), cs.clue_count])
	_check(kb.get_notes().is_empty() and kb.get_favorites().is_empty(),
		tag + " KnowledgeBase 笔记/收藏已清", "notes=%d fav=%d" % [kb.get_notes().size(), kb.get_favorites().size()])
	_check(dp.progress.is_empty(), tag + " DialogueProgress 已清")
	_check(mm.unlocked_locations.is_empty(), tag + " MapManager 解锁地点已清")
	_check(cm.current_case.is_empty() and cm.case_progress.is_empty()
		and cm.unlocked_locations.is_empty() and cm.completed_milestones.is_empty(),
		tag + " CaseManager 已清")
	_check(bs.unlocked.is_empty(), tag + " BadgeSystem 已清")
	_check(es.case_endings.is_empty(), tag + " EndingSystem 已清")
	_check(ps.case_nodes.is_empty(), tag + " ProgressSystem 已清")
	_check(ts.timeline_entries.is_empty(), tag + " TimelineSystem 已清")
	_check(tools.unlocked_tools == DEFAULT_TOOLS and tools.selected_tool == "",
		tag + " ToolSystem 回到默认解锁/未选中", "unlocked=%s selected='%s'" % [str(tools.unlocked_tools), tools.selected_tool])
	_check(dm._interactions_since_last_clue == 0 and dm._wrong_inference_count == 0,
		tag + " DifficultyManager 动态计数已清")
	_check(int(dm.current_difficulty) == int(settings.get_setting("default_difficulty")),
		tag + " DifficultyManager 回到用户默认难度",
		"cur=%d default=%d" % [int(dm.current_difficulty), int(settings.get_setting("default_difficulty"))])


func _run() -> void:
	var n := {
		"gm": root.get_node_or_null("/root/GameManager"),
		"sm": root.get_node_or_null("/root/SaveManager"),
		"auth": root.get_node_or_null("/root/AuthManager"),
		"api": root.get_node_or_null("/root/APIManager"),
		"star": root.get_node_or_null("/root/StarRatingSystem"),
		"cs": root.get_node_or_null("/root/ClueSystem"),
		"kb": root.get_node_or_null("/root/KnowledgeBaseSystem"),
		"dp": root.get_node_or_null("/root/DialogueProgress"),
		"mm": root.get_node_or_null("/root/MapManager"),
		"cm": root.get_node_or_null("/root/CaseManager"),
		"bs": root.get_node_or_null("/root/BadgeSystem"),
		"es": root.get_node_or_null("/root/EndingSystem"),
		"ps": root.get_node_or_null("/root/ProgressSystem"),
		"ts": root.get_node_or_null("/root/TimelineSystem"),
		"tools": root.get_node_or_null("/root/ToolSystem"),
		"dm": root.get_node_or_null("/root/DifficultyManager"),
		"settings": root.get_node_or_null("/root/SettingsManager"),
		"save_system": root.get_node_or_null("/root/SaveSystem"),
	}
	for k in n:
		if n[k] == null:
			print("[FAIL] autoload 缺失: ", k)
			quit(1)
			return

	var gm = n.gm
	var sm = n.sm
	var auth = n.auth
	var api = n.api
	var dm = n.dm
	var settings = n.settings
	var save_system = n.save_system

	# 彻底断网：清身份（has_identity() 为假）+ base_url 指不可达地址 → 全程零云端请求
	api.auth_token = ""
	api.guest_id = ""
	api.is_online = false
	api.base_url = "http://127.0.0.1:1"
	sm.local_only_once = true
	_wipe_ns(sm)

	# 用户设置（不该被登出抹掉）：种一个可辨识的音量值 + 记下默认难度
	var orig_volume = settings.settings.get("master_volume", 1.0)
	var orig_default_diff = int(settings.get_setting("default_difficulty"))
	settings.settings["master_volume"] = 0.37

	var stub := StubScene.new()
	root.add_child(stub)
	current_scene = stub

	# ============ 1) A 登录 → 种满进度 → logout() ============
	auth.current_auth_state = auth.AuthState.REGISTERED
	auth.user_data = {"id": NS, "username": "user_a"}
	auth.session_token = "probe_token_a"
	gm.is_guest = false
	_plant_progress(n)
	# 让难度与用户默认值不同，验证登出后确实回到默认（而不是碰巧相同）
	dm.set_difficulty((orig_default_diff + 1) % 3)
	dm.record_interaction()
	dm.record_wrong_inference()
	_check_planted("[1 登出前]", n)
	_check(int(dm.current_difficulty) != orig_default_diff, "[1 登出前] 难度已偏离默认",
		"cur=%d default=%d" % [int(dm.current_difficulty), orig_default_diff])
	_check(sm.has_active_progress(), "[1 登出前] has_active_progress 为真")

	auth.logout()
	print("--- A 已 logout() ---")
	_check_cleared("[1 登出后]", n)
	_check(gm.is_guest and auth.current_auth_state == auth.AuthState.GUEST and auth.session_token == ""
		and auth.user_data.is_empty(), "[1 登出后] 认证态回到游客")
	_check(is_equal_approx(float(settings.settings.get("master_volume", -1.0)), 0.37)
		and int(settings.get_setting("default_difficulty")) == orig_default_diff,
		"[1 登出后] 用户设置未被误清", "master_volume=" + str(settings.settings.get("master_volume")))

	# ============ 2) B 登录 → 重新开始 → 新存档无 A 残留 ============
	auth.current_auth_state = auth.AuthState.REGISTERED
	auth.user_data = {"id": NS + "_b", "username": "user_b"}
	gm.is_guest = false
	_plant_progress(n)          # 模拟「换号前上一局残留仍在内存」的最坏情况
	save_system.new_game()      # 「重新开始」
	print("--- B 已 new_game() ---")
	_check_cleared("[2 new_game 后]", n)

	gm.current_case_id = "case_b"
	gm.current_scene_id = "scene1"
	sm._build_save_data()
	var payload: Dictionary = sm.save_data.duplicate(true)
	var blob := JSON.stringify(payload)
	_check(payload.get("case_id", "") == "case_b", "[2] 新档 case_id=case_b")
	_check(payload.get("clue_count", -1) == 0 and payload.get("clue_states", {}).is_empty()
		and payload.get("collected_clues", []).is_empty() and payload.get("case_wall_state", {}).is_empty(),
		"[2] 新档无线索残留")
	_check(payload.get("observation_score", -1) == 0 and payload.get("reasoning_score", -1) == 0
		and payload.get("insight_score", -1) == 0 and payload.get("star_chains", {}).is_empty()
		and payload.get("case_branch_log", {}).is_empty(),
		"[2] 新档无星级残留")
	_check(payload.get("badges", {}).is_empty() and payload.get("endings", {}).is_empty()
		and payload.get("progress", {}).is_empty() and payload.get("timeline", {}).is_empty(),
		"[2] 新档无徽章/结局/进度/时间线残留")
	_check(payload.get("kb_notes", []).is_empty() and payload.get("kb_favorites", []).is_empty(),
		"[2] 新档无笔记/收藏残留")
	_check(payload.get("dialogue_progress", {}).is_empty() and payload.get("unlocked_locations", []).is_empty()
		and payload.get("completed_milestones", []).is_empty() and payload.get("scene_state", {}).is_empty(),
		"[2] 新档无对话/地图/里程碑/场景态残留")
	var p_tools: Dictionary = payload.get("tools", {})
	_check(p_tools.get("unlocked", []) == DEFAULT_TOOLS and p_tools.get("selected", "") == "",
		"[2] 新档工具为默认态", str(p_tools))
	_check(not blob.contains("case_a") and not blob.contains("A_NOTE") and not blob.contains("A_TIMELINE")
		and not blob.contains("A_MARK") and not blob.contains("A_SUMMARY"),
		"[2] 新档 JSON 全文不含 A 的任何标记")

	# ============ 3a) handle_auth_expired：主菜单（无活跃进度）→ 清空 ============
	_plant_progress(n)
	gm.current_case_id = ""
	gm.current_scene_id = ""
	current_scene = null         # 主菜单：没有带 _do_save 的场景
	_check(not sm.has_active_progress(), "[3a] 主菜单场景 has_active_progress 为假")
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": NS, "username": "user_a"}
	gm.is_guest = false
	auth.handle_auth_expired()
	print("--- 3a 主菜单会话失效 ---")
	_check_cleared("[3a 失效后]", n)
	_check(auth.current_auth_state == auth.AuthState.GUEST and gm.is_guest, "[3a] 已降级为游客")

	# ============ 3b) handle_auth_expired：正在场景里玩 → 保留当前这局，logout 仍清空 ============
	current_scene = stub
	auth.current_auth_state = auth.AuthState.LOGGED_IN
	auth.user_data = {"id": NS, "username": "user_a"}
	auth.session_token = "probe_token_b"
	gm.is_guest = false
	_plant_progress(n)
	_check(sm.has_active_progress(), "[3b] 场景中 has_active_progress 为真")
	auth.handle_auth_expired()
	print("--- 3b 场景中会话失效 ---")
	_check(auth.current_auth_state == auth.AuthState.GUEST and gm.is_guest, "[3b] 已降级为游客")
	_check(n.star.chains.size() == 1 and n.cs.clue_count == 3 and n.kb.get_notes().size() == 1
		and n.bs.unlocked.size() == 1,
		"[3b] 场景中令牌过期不清内存态（不抹掉正在玩的这一局）",
		"chains=%d clues=%d notes=%d badges=%d" % [n.star.chains.size(), n.cs.clue_count, n.kb.get_notes().size(), n.bs.unlocked.size()])
	auth.logout()
	_check_cleared("[3b 随后 logout]", n)

	# ============ 收尾 ============
	settings.settings["master_volume"] = orig_volume
	dm.reset_to_default()
	_wipe_ns(sm)
	current_scene = null
	gm.current_case_id = ""
	gm.current_scene_id = ""
	auth.current_auth_state = auth.AuthState.GUEST
	auth.user_data = {}
	gm.is_guest = true

	print("")
	print("ASSERT pass=%d fail=%d" % [_pass, _fail])
	if _fail == 0:
		print("LOGOUT_RESET_OK — 登出/会话失效/新游戏 清空全部内存态进度，用户设置保留")
		quit(0)
	else:
		print("LOGOUT_RESET_FAIL — ", _fail, " 项失败")
		quit(1)
