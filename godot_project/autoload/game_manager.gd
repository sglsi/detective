extends Node

## GameManager — 游戏全局管理器
## 管理游戏状态机：BOOT → MAIN_MENU → IN_GAME ⇄ PAUSED → GAME_OVER
## 连接前后端架构的核心枢纽：
##   认证状态 ─→ 存档策略（本地/云端）
##   网络状态 ─→ 同步策略（在线同步/离线降级）
##   游戏状态 ─→ UI 切换 + 存档触发

# ============ 状态枚举 ============

enum GameState {
	BOOT,
	MAIN_MENU,
	IN_GAME,
	PAUSED,
	GAME_OVER
}

# ============ 变量 ============

var current_state: GameState = GameState.BOOT
var is_guest: bool = true
var has_existing_save: bool = false
var current_case_id: String = ""
var current_scene_id: String = ""
var current_slot: int = 0          # 当前活跃存档槽位（0..2），存/读档默认目标
var game_start_time: int = 0
var is_online: bool = false
var completed_milestones: Array = []  # 已完成里程碑 ID 列表（P5-1 存档补全）
var scene_state: Dictionary = {}      # 场景内运行状态 {phase, clue_ids, ...}（存档精度用）

# ============ 生命周期 ============

func _ready() -> void:
	# 连接网络状态变化（从 APIManager）
	if APIManager:
		APIManager.connectivity_changed.connect(_on_connectivity_changed)
	
	# 连接认证状态变化（从 AuthManager）
	if AuthManager:
		AuthManager.auth_state_changed.connect(_on_auth_changed)
	
	# 连接系统事件
	_safe_connect(SystemEventBus.game_saved, _on_game_saved)
	
	# 初始状态
	_change_state(GameState.MAIN_MENU)

func _on_connectivity_changed(online: bool) -> void:
	is_online = online
	if online:
		SystemEventBus.emit_signal("network_online")
		# 网络恢复 → 刷新离线队列
		if APIManager.get_pending_count() > 0:
			APIManager.flush_pending()
		# 注册用户（且确有可用令牌）网络恢复 → 同步存档。
		# 只看 is_guest 不够：注册接口若不返回令牌、或会话被降级，is_guest 仍可能为
		# false，此时发出的请求没有任何凭据 → 只会拿到 401（控制台红字）。
		if not is_guest and APIManager.has_auth_token() and SaveManager:
			_sync_cloud_save()
	else:
		SystemEventBus.emit_signal("network_offline")

func _on_auth_changed(_old: int, new_state: int) -> void:
	# 认证状态变化影响存档策略
	if new_state == AuthManager.AuthState.LOGGED_IN:
		is_guest = false
		# 有活跃进度时不得自动读档：load_game() 会把内存里正在玩的进度换成账号旧档，
		# 玩家随后选「保留当前进度」存下去的就是被换掉的旧档（且无副本可恢复）。
		# 读档改由 AuthPanel 的二选一显式完成；无活跃进度（主菜单登录）保持原行为。
		if SaveManager == null or not SaveManager.has_active_progress():
			_sync_cloud_data()
	elif new_state == AuthManager.AuthState.GUEST:
		is_guest = true

func _on_game_saved(_save_id: String, _timestamp: int) -> void:
	# 存档后更新案件进度（注册用户）
	# 仅「确实持有可用令牌的注册用户」才上报：is_guest 只是状态标记，
	# 会话失效期间它仍为 false，若只判它就会用空令牌发出必然 401 的请求。
	if is_guest or APIManager == null or not APIManager.is_online or not APIManager.has_auth_token():
		return
	var cid := _resolved_case_id()
	if cid.is_empty():
		push_warning("[GameManager] 存档后上报进度缺少 case_id，已跳过")
		return
	var progress = {
		"status": "in_progress",
		"clues_found": ClueSystem.clue_count if ClueSystem else 0,
		"observation_stars": StarRatingSystem.observation_score if StarRatingSystem else 0,
		"reasoning_stars": StarRatingSystem.reasoning_score if StarRatingSystem else 0,
		"insight_stars": StarRatingSystem.insight_score if StarRatingSystem else 0,
	}
	APIManager.update_case_progress(cid, progress)

## 取当前案件 ID（去掉首尾空白）；为空说明尚未进入任何案件
func _resolved_case_id() -> String:
	return current_case_id.strip_edges()

# ============ 状态管理 ============

func _change_state(new_state: GameState) -> void:
	var old = current_state
	current_state = new_state
	
	if SystemEventBus:
		SystemEventBus.emit_signal("game_state_changed", new_state)
	
	# 状态变化时的额外逻辑
	match new_state:
		GameState.IN_GAME:
			game_start_time = Time.get_ticks_msec()
		GameState.PAUSED:
			SystemEventBus.emit_signal("game_paused")
		GameState.GAME_OVER:
			SystemEventBus.emit_signal("game_over", "normal")

# ============ 游戏操作 ============

## 开始新案件
func start_case(case_id: String) -> void:
	current_case_id = case_id
	_change_state(GameState.IN_GAME)
	
	if CaseEventBus:
		CaseEventBus.emit_signal("case_started", case_id)
	
	# 初始化案件进度（注册用户云端记录）。同样要求"确有可用令牌"，否则跳过。
	if not is_guest and APIManager and APIManager.is_online and APIManager.has_auth_token():
		var cid := case_id.strip_edges()
		if cid.is_empty():
			push_warning("[GameManager] start_case 收到空 case_id，已跳过进度上报")
			return
		APIManager.update_case_progress(cid, {
			"status": "in_progress",
			"started_at": Time.get_datetime_string_from_system(),
		})

## 继续案件（从存档加载后）
func continue_case(case_id: String, scene_id: String) -> void:
	current_case_id = case_id
	current_scene_id = scene_id
	_change_state(GameState.IN_GAME)
	
	if CaseEventBus:
		CaseEventBus.emit_signal("case_loaded", case_id)

## 暂停
func pause_game() -> void:
	if current_state == GameState.IN_GAME:
		_change_state(GameState.PAUSED)

## 继续
func resume_game() -> void:
	if current_state == GameState.PAUSED:
		_change_state(GameState.IN_GAME)

## 结束案件
func end_case(reason: String = "completed") -> void:
	_change_state(GameState.GAME_OVER)
	SystemEventBus.emit_signal("case_completed", current_case_id, {
		"observation": StarRatingSystem.observation_score if StarRatingSystem else 0,
		"reasoning": StarRatingSystem.reasoning_score if StarRatingSystem else 0,
		"insight": StarRatingSystem.insight_score if StarRatingSystem else 0,
	})

## 返回主菜单
func return_to_menu() -> void:
	_change_state(GameState.MAIN_MENU)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

# ============ 注册/登录 ============

## 注册用户。仅转发给 AuthManager，**不做游客数据迁移**：
## 游客进度在内存里（autoload），注册后由 AuthPanel 让当前场景 `_do_save()` 直接存进新账号。
func register_user(username: String, email: String, password: String, phone: String = "") -> void:
	if AuthManager:
		AuthManager.register(username, email, password, phone)

## 登录
func login_user(email: String, password: String) -> void:
	if AuthManager:
		AuthManager.login(email, password)

# ============ 云端同步 ============

## 登录后同步云端数据
func _sync_cloud_data() -> void:
	if not APIManager or not APIManager.is_online:
		return
	
	print("[GameManager] 同步云端数据...")
	
	# 拉取最新存档
	if SaveManager:
		SaveManager.load_game()
	
	# 拉取所有案件进度
	APIManager.get_all_progress()

## 同步云端存档
## 判据同 _on_connectivity_changed：注册用户**且确有令牌**才走云端
## 未进入案件（主菜单/登录界面）时没有进度可同步：此时存档的 case_id 为空，
## 上传会被后端 400 拒绝，且空数据会覆盖本地真实存档。
## await + 看返回值：原先丢弃 status，云端同步失败时玩家毫无感知。
var _cloud_save_running: bool = false

func _sync_cloud_save() -> void:
	if _cloud_save_running:
		return
	if is_guest or APIManager == null or not APIManager.has_auth_token() or SaveManager == null:
		return
	if _resolved_case_id().is_empty():
		return
	_cloud_save_running = true
	var res: Dictionary = await SaveManager.save_game()
	_cloud_save_running = false
	var status := str(res.get("status", ""))
	if status == "cloud_failed" or status == "local_failed":
		print("[GameManager] 云端同步存档失败 (status=", status, "): ",
			str(res.get("message", res.get("text", ""))))
		SaveManager.notify_result(res)

# ============ 状态查询 ============

func get_game_duration_seconds() -> float:
	if game_start_time == 0:
		return 0
	return (Time.get_ticks_msec() - game_start_time) / 1000.0

func is_in_game() -> bool:
	return current_state == GameState.IN_GAME

func is_paused() -> bool:
	return current_state == GameState.PAUSED

# ============ 里程碑（P5-1 存档补全） ============

## 标记一个里程碑为已完成（去重）
func add_milestone(milestone_id: String) -> void:
	if not completed_milestones.has(milestone_id):
		completed_milestones.append(milestone_id)

## 查询已完成的里程碑列表（供存档收集）
func get_completed_milestones() -> Array:
	return completed_milestones.duplicate()

## 从存档字典恢复里程碑（供读档恢复）
func restore_milestones(milestones: Array) -> void:
	completed_milestones.clear()
	for m in milestones:
		if not completed_milestones.has(m):
			completed_milestones.append(m)

# ============ 通用存/读档（各场景复用） ============

## 保存进度 — 各场景点保存按钮时调用
## phase: 当前阶段枚举值（如 Phase.GARDEN_OBSERVE）转为 int
## data: 场景专有数据字典（如 {"clue_ids":["c201","c202"], "phase_name":"garden"}）
## slot: 指定存档槽位（0..2）；缺省 -1 表示自动分配（空槽位优先，满则覆盖最旧）。
## 保存进度 — 各场景点保存按钮时调用。返回 SaveManager 的统一状态结果
## （status/error/synced/queued/text），调用方据此如实提示，不要自己编「已保存」。
func do_save(phase: int, data: Dictionary, slot: int = -1) -> Dictionary:
	if slot >= 0:
		current_slot = slot
	elif SaveManager:
		current_slot = SaveManager.pick_auto_slot()
	scene_state = data
	scene_state["phase"] = phase
	scene_state["scene_id"] = current_scene_id
	scene_state["slot"] = current_slot
	print("[GameManager.do_save] slot=", current_slot, " phase=", phase, " scene_state=", scene_state)
	if SaveManager:
		return await SaveManager.save_to_slot(current_slot)
	return {"error": true, "status": "local_failed", "message": "存档系统不可用", "text": "保存失败，请重试"}

## 加载进度 — 检查是否有恢复的存档状态
## 返回 saved Dictionary（包含 phase + scene 专有数据）；无存档返回空字典
## slot: 指定读取槽位；缺省 -1 表示沿用当前 current_slot。
func do_load(slot: int = -1) -> Dictionary:
	if slot >= 0:
		current_slot = slot
	if not SaveManager:
		return {}
	var ok = await SaveManager.load_slot(current_slot)
	if ok and not scene_state.is_empty():
		return scene_state.duplicate()
	return {}

## 清除全部内存态进度（新游戏 / 登出 / 会话失效时调用）。
## 只清玩家进度；SettingsManager 里的用户设置（音量、语言、默认难度等）不动。
func clear_save() -> void:
	scene_state.clear()
	current_case_id = ""
	current_scene_id = ""
	current_slot = 0
	completed_milestones.clear()
	game_start_time = 0
	has_existing_save = false
	if StarRatingSystem:
		StarRatingSystem.reset()
	if ClueSystem:
		ClueSystem.clear_collected()
		ClueSystem.restore_clue_states({})
	if KnowledgeBaseSystem:
		KnowledgeBaseSystem.reset_progress()
	if DialogueProgress:
		DialogueProgress.restore_dialogue_progress({})
	if MapManager:
		MapManager.restore_unlocked_locations([])
	if CaseManager:
		CaseManager.reset_progress()
	if BadgeSystem:
		BadgeSystem.reset()
	if EndingSystem:
		EndingSystem.restore_endings({})
	if ProgressSystem:
		ProgressSystem.restore_progress({})
	if TimelineSystem:
		TimelineSystem.restore_timeline({})
	if ToolSystem:
		ToolSystem.reset_state()
	if DifficultyManager:
		DifficultyManager.reset_to_default()

# ============ 辅助 ============

func _safe_connect(sig: Signal, callable: Callable) -> void:
	if not sig.is_connected(callable):
		sig.connect(callable)
