extends SceneTree
## 端到端验证：真实场景实例「存档 → 读档 → _restore_saved_state 恢复」跨非对话阶段
## 复用单个 sceneB 实例、每轮直接调用 _restore_saved_state()，避免实例累积触发 lambda 释放误报。
## 非对话阶段（2/3/4/5）的 _phase 恢复后不会被对话自动推进改动，是验证「阶段漏写」bug 的关键。

func _initialize() -> void:
	await process_frame
	await process_frame
	# 看门狗：无论如何保证进程退出，避免协程因偶发 lambda 错误挂死导致无输出
	var wd = create_timer(25.0)
	wd.timeout.connect(_watchdog_quit)

	var GameManager = root.get_node_or_null("/root/GameManager")
	var SaveManager = root.get_node_or_null("/root/SaveManager")
	var ClueSystem = root.get_node_or_null("/root/ClueSystem")
	var SaveSystem = root.get_node_or_null("/root/SaveSystem")
	var APIManager = root.get_node_or_null("/root/APIManager")
	var AuthManager = root.get_node_or_null("/root/AuthManager")

	if not (GameManager and SaveManager and ClueSystem and SaveSystem and APIManager):
		print("P10_FAIL autoloads missing")
		quit(); return
	APIManager.is_online = false
	# 防呆：老探针不测网络，强制不可达 + 清空身份，避免误连开发/真实后端
	APIManager.base_url = "http://127.0.0.1:1"
	APIManager.auth_token = ""
	APIManager.guest_id = ""
	# 登录态前提：游客门禁上线后 AuthManager 默认 GUEST 会把存档拦成 blocked
	if AuthManager:
		AuthManager.current_auth_state = AuthManager.AuthState.LOGGED_IN
		AuthManager.user_data = {"id": "p10_probe_user", "username": "p10_probe"}

	var packed = load("res://scenes/scene1.tscn")
	if not packed:
		print("P10_FAIL scene1.tscn load failed")
		quit(); return

	var sceneA = packed.instantiate()
	root.add_child(sceneA)
	await process_frame
	await process_frame

	# 复用单个 sceneB，避免反复实例化/释放触发 lambda 误报
	var sceneB = packed.instantiate()
	root.add_child(sceneB)
	await process_frame
	await process_frame

	var all_ok = true
	var targets = [2, 3, 4, 5]
	for target in targets:
		SaveSystem.new_game()
		# 存档入口校验 case_id 非空（未进案件不写档）→ 探针需给当前案件
		GameManager.current_case_id = "case1"
		if FileAccess.file_exists("user://save_game.json"):
			DirAccess.remove_absolute("user://save_game.json")

		# 线索 id 取观察器实际热点（难度过滤后的集合）：硬编码的 "face" 已拆分为
		# face_dark/face_haggard，干扰项 sleeve/limp 会按难度概率被过滤，硬编码必然对不上。
		var w_ids: Array = []
		for hs in sceneA._watson_obs._hotspots:
			w_ids.append(str(hs.get("id", "")))
		var m_ids: Array = []
		for hs in sceneA._messenger_obs._hotspots:
			m_ids.append(str(hs.get("id", "")))
		for cid in w_ids:
			sceneA._on_collect_clue(cid, {"name": cid, "desc": "d", "correct": true}, "watson")
			sceneA._watson_obs.mark_recorded(cid)
		for cid in m_ids:
			sceneA._on_collect_clue(cid, {"name": cid, "desc": "d", "correct": true}, "messenger")
			sceneA._messenger_obs.mark_recorded(cid)

		sceneA._phase = target
		GameManager.is_guest = false
		await sceneA._do_save()
		await process_frame

		# 自动分配槽位（空槽优先）→ 必须读回刚存的那个槽位，不能固定 load_game() 的槽位 0
		var saved_slot: int = GameManager.current_slot
		APIManager.is_online = false
		var load_ok = await SaveManager.load_slot(saved_slot)
		if not load_ok:
			print("P10_FAIL phase=", target, " load_game 失败")
			all_ok = false; break

		# 直接驱动真实恢复逻辑（与 _ready 中调用完全一致）
		var restored = sceneB._restore_saved_state()
		await process_frame
		await process_frame

		var got = sceneB._phase
		var w_rec = sceneB._watson_obs.get_recorded()
		var m_rec = sceneB._messenger_obs.get_recorded()
		var cs_w = ClueSystem.get_collected("watson").size()
		var cs_m = ClueSystem.get_collected("messenger").size()

		# 死局防御后的预期：恢复到观察阶段(2/4)但线索已集齐时，场景会自动
		# 推进到对应推理阶段(3/5)——否则 all_recorded 永不触发、场景永久卡死。
		var expected = target
		if target == 2 and w_rec >= sceneA._watson_obs.needs_count(): expected = 3
		if target == 4 and m_rec >= sceneA._messenger_obs.needs_count(): expected = 5
		var phase_ok = (got == expected) and restored
		var obs_ok = (target in [2, 3]) and (w_rec == w_ids.size()) or (target in [4, 5]) and (m_rec == m_ids.size())
		var clue_ok = (cs_w == w_ids.size() and cs_m == m_ids.size())
		print("[P10] 目标phase=", target, " → 实际phase=", got, " restored=", restored,
			" watson_rec=", w_rec, " messenger_rec=", m_rec,
			" clue(w/m)=", cs_w, "/", cs_m,
			" | phase_ok=", phase_ok, " obs_ok=", obs_ok, " clue_ok=", clue_ok)
		if not (phase_ok and obs_ok and clue_ok):
			all_ok = false

	if all_ok:
		print("P10_E2E_OK 全阶段存读档恢复通过（非对话阶段 _phase 与线索均正确）")
	else:
		print("P10_FAIL 存在阶段恢复错误")
	quit()

## 看门狗兜底：若测试协程因任何原因卡死，强制退出并刷出缓冲日志
func _watchdog_quit() -> void:
	print("P10_WATCHDOG 超时强制退出（测试协程疑似挂死）")
	quit()
