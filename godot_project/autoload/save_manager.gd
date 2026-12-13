extends Node

## SaveManager — 存档管理器
## M1 策略：服务端覆盖（同一用户+同一案件，最新时间戳为准）
## M2+ 策略：案件级合并（预留）
##
## 双模式支持：
##   - 游客模式：本地 JSON 文件存储
##   - 注册用户：云端 Supabase 同步 + 本地缓存

# ============ 信号 ============

signal game_saved(save_id: String, timestamp: int)
signal game_loaded(save_id: String, case_id: String)
signal save_sync_failed(error: String)
signal no_save_found

# ============ 存档结果状态 ============
# 只用 error 布尔无法区分「真同步成功」与「只存了本机」，是「显示已保存、其实没上云」
# 的根源。所有保存路径统一返回带 status 的结果，UI 按 status 如实提示。
const STATUS_SYNCED := "synced"              # 本地写成功 + 云端同步成功
const STATUS_QUEUED := "queued"              # 本地写成功 + 离线入队（尚未同步）
const STATUS_CLOUD_FAILED := "cloud_failed"  # 本地写成功 + 云端同步失败
const STATUS_LOCAL_FAILED := "local_failed"  # 本地写盘失败
const STATUS_BLOCKED := "blocked"            # 无可保存进度 / 无效槽位

# ============ 数据 ============

var save_data: Dictionary = {}
var save_version: int = 1
var last_save_timestamp: int = 0
var last_save_id: String = ""
var last_save_slot: int = 0

# ============ 多槽位存档 ============
# 3 个本地槽位，按登录用户隔离，存于 user://saves/<用户>/slot_0.json .. slot_2.json。
# 各用户的存档相互独立：用户 A 登录看不到用户 B 的存档。
# 保存不需要玩家选槽位：自动分配（先用空槽位，满了覆盖最旧的），
# 形成「最近 3 次存档」滚动历史；读档列表按时间倒序（最新在上）。
const SLOT_COUNT: int = 3
const SLOT_DIR: String = "user://saves/"
const SLOT_FILE_PREFIX: String = "slot_"

## 云端同步的节流窗口（秒）：短时间内重复触发（打开多个面板）只请求一次
const SYNC_THROTTLE_SEC: int = 10
var _last_sync_time: int = 0

## 文件名安全化：仅保留字母/数字/下划线/连字符，其余替换为下划线
func _sanitize_dir_name(raw: String) -> String:
	var out := ""
	for ch in raw:
		var c: String = ch
		if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "_" or c == "-":
			out += c
		else:
			out += "_"
	return out if not out.is_empty() else "unknown"

## 当前用户的存档命名空间（登录用户 = user_id；游客 = guest）
func _user_namespace() -> String:
	if AuthManager and AuthManager.is_authenticated():
		var raw: String = str(AuthManager.get_user_id())
		if raw.is_empty():
			raw = str(AuthManager.get_username())
		return _sanitize_dir_name(raw)
	return "guest"

## 当前用户的存档目录（user:// 相对路径形式，供 make_dir_recursive 用）
func _user_save_subdir() -> String:
	return "saves/" + _user_namespace()

## 槽位 N 的文件路径（按当前登录用户隔离）
func slot_path(slot: int) -> String:
	return SLOT_DIR + _user_namespace() + "/" + SLOT_FILE_PREFIX + str(slot) + ".json"

## 是否存在任意槽位存档（用于「继续游戏」可用性）
func has_any_save() -> bool:
	for i in SLOT_COUNT:
		if get_slot_meta(i).get("exists", false):
			return true
	return false

## 读取单个槽位的摘要信息（不加载完整进度，仅用于列表展示）
func get_slot_meta(slot: int) -> Dictionary:
	var path = slot_path(slot)
	if not FileAccess.file_exists(path):
		return {"slot": slot, "exists": false, "timestamp": 0, "scene_id": "", "case_id": "", "difficulty": 0, "label": ""}
	var file = FileAccess.open(path, FileAccess.READ)
	var text = file.get_as_text()
	file.close()
	var json = JSON.parse_string(text)
	if not json:
		return {"slot": slot, "exists": false, "timestamp": 0, "scene_id": "", "case_id": "", "difficulty": 0, "label": ""}
	# 空 case_id 的档是历史缺陷产物（未进案件时被自动存档覆盖）：视为不存在，
	# 否则「继续游戏」会load到空进度，且会挡住云端权威副本回填。
	if str(json.get("case_id", "")).strip_edges().is_empty():
		return {"slot": slot, "exists": false, "timestamp": 0, "scene_id": "", "case_id": "", "difficulty": 0, "label": ""}
	return {
		"slot": slot,
		"exists": true,
		"timestamp": json.get("timestamp", 0),
		"scene_id": json.get("scene_id", ""),
		"case_id": json.get("case_id", ""),
		"difficulty": json.get("difficulty", 0),
		"label": json.get("label", ""),
	}

## 读取全部槽位的摘要列表（按槽位号顺序）
func get_slot_list() -> Array:
	var list: Array = []
	for i in SLOT_COUNT:
		list.append(get_slot_meta(i))
	return list

## 读取「已有存档」的槽位摘要，按时间倒序（最新在最上面）——读档面板专用
func get_slot_list_sorted() -> Array:
	var list: Array = []
	for i in SLOT_COUNT:
		var meta = get_slot_meta(i)
		if meta.get("exists", false):
			list.append(meta)
	list.sort_custom(func(a, b): return int(a.get("timestamp", 0)) > int(b.get("timestamp", 0)))
	return list

## 自动分配存档槽位：优先空槽位；全满时覆盖时间戳最旧的槽位。
## 保存永远不需要玩家手选槽位（滚动保留最近 SLOT_COUNT 次存档）。
func pick_auto_slot() -> int:
	var oldest_slot := 0
	var oldest_ts := 9223372036854775807
	for i in SLOT_COUNT:
		var meta = get_slot_meta(i)
		if not meta.get("exists", false):
			return i
		var ts := int(meta.get("timestamp", 0))
		if ts < oldest_ts:
			oldest_ts = ts
			oldest_slot = i
	return oldest_slot

## 删除指定槽位存档
func clear_slot(slot: int) -> void:
	var path = slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

# ============ 生命周期 ============

func _ready() -> void:
	# 连接认证状态变化
	if AuthManager:
		AuthManager.auth_state_changed.connect(_on_auth_changed)

	# 连接网络状态变化
	if APIManager:
		APIManager.connectivity_changed.connect(_on_connectivity_changed)

	# 启动后拉一次云端存档，把云端较新的槽位写回本地缓存。
	# 本地缓存（Web 端 IndexedDB）会随环境重建/换设备消失，
	# 这一步保证玩家重新进入游戏时读档面板仍能看到自己的存档。
	_sync_from_server_deferred()

func _sync_from_server_deferred() -> void:
	# 等一帧再发：此时 autoload 之间的连接与网络探测都已就绪
	await get_tree().process_frame
	if APIManager and APIManager.is_online and APIManager.has_identity():
		await sync_from_server()

func _on_auth_changed(_old: int, new_state: int) -> void:
	## 认证状态变化时，考虑迁移本地存档到云端
	if new_state == AuthManager.AuthState.LOGGED_IN and has_local_save():
		print("[SaveManager] 检测到本地存档，提示用户是否迁移到云端")
		# TODO: 弹出对话框询问用户是否迁移
		# 登录后云端与本地是同一个存档空间（新账号除外），直接同步一次
		await sync_from_server(true)

func _on_connectivity_changed(online: bool) -> void:
	if online and APIManager.get_pending_count() > 0:
		print("[SaveManager] 网络恢复，尝试同步待处理存档")
		APIManager.flush_pending()
	if online and APIManager.has_identity():
		await sync_from_server(true)

# ============ 存档操作 ============

## 保存游戏
## 设计：本地缓存文件（user://save_game.json）是会话内读档的权威来源，
## 每次存档都先写本地；注册用户在线时再同步到云端（云端异常不影响本地已存）。
## 这样无论网络/后端如何波动，存档→读档一定闭环（符合「存/读档是通用功能」原则）。
## 默认存档（无槽位参数）写入槽位 0，保持旧调用方兼容
func save_game() -> Dictionary:
	return await save_to_slot(0)

## 保存到指定槽位（0..SLOT_COUNT-1）。本地槽位文件为权威；有身份时再镜像云端。
## 返回结构（所有保存路径一致）：
##   status       : STATUS_* 五种之一
##   error        : true 仅表示「本地没有成功写入」（cloud_failed/queued 都是 false）
##   local_saved  : 本地槽位是否写入成功
##   synced       : 云端是否真的同步成功
##   queued       : 是否因离线/无网入队等待同步
##   text         : 可直接展示给玩家的文案
func save_to_slot(slot: int) -> Dictionary:
	if slot < 0 or slot >= SLOT_COUNT:
		return _status_result(STATUS_BLOCKED, {}, "无效存档槽位: " + str(slot))
	_build_save_data()
	# 尚未进入任何案件（主菜单/登录界面）时没有进度可存：写下去会用空数据
	# 覆盖玩家真实存档，上传也会被后端以 400「缺少 case_id」拒绝。
	if str(save_data.get("case_id", "")).strip_edges().is_empty():
		return _status_result(STATUS_BLOCKED, {}, "尚未进入案件，没有可保存的进度")
	save_data["slot"] = slot
	last_save_slot = slot

	# 1) 始终写入本地槽位（权威副本）
	var local_res = _write_slot_file(slot, save_data)
	if local_res.get("error", true):
		return _status_result(STATUS_LOCAL_FAILED, local_res, str(local_res.get("message", "本地存档写入失败")))

	# 2) 有可用身份（登录令牌 **或** 游客 ID）时同步到云端（仅作镜像，失败不影响本地）。
	#    ⚠️ 判据必须是 has_identity() 而不是「非游客」：客户端可能处于
	#    「自认已登录、却没有任何凭据」的状态（注册接口未返回令牌 / 会话已被降级），
	#    此时发出的 POST /api/saves 既无 Authorization 也无 X-Guest-ID，
	#    后端只能回 401「未提供认证令牌」——功能没变好，只多一条控制台红字。
	if APIManager == null or not APIManager.has_identity():
		return _status_result(STATUS_CLOUD_FAILED, local_res, "尚无可用身份，云端同步不可用")

	var server_res = await _save_to_server()
	if not server_res.get("error", true):
		var merged := local_res.duplicate()
		for k in ["save_id", "timestamp"]:
			if server_res.has(k):
				merged[k] = server_res[k]
		return _status_result(STATUS_QUEUED if server_res.get("queued", false) else STATUS_SYNCED, merged)
	return _status_result(STATUS_CLOUD_FAILED, local_res, str(server_res.get("message", "云端同步失败")))

## 组装统一状态结果。base 通常是本地写入的结果（保留 slot/save_id/timestamp）。
func _status_result(status: String, base: Dictionary, message: String = "") -> Dictionary:
	var res := base.duplicate()
	res["status"] = status
	res["local_saved"] = status == STATUS_SYNCED or status == STATUS_QUEUED or status == STATUS_CLOUD_FAILED
	res["synced"] = status == STATUS_SYNCED
	res["queued"] = status == STATUS_QUEUED
	res["error"] = status == STATUS_LOCAL_FAILED or status == STATUS_BLOCKED
	if message != "":
		res["message"] = message
	var t := status_text(status)
	res["text"] = t if t != "" else str(res.get("message", ""))
	return res

## 状态 → 玩家可见文案
func status_text(status: String) -> String:
	match status:
		STATUS_SYNCED: return "已保存并同步"
		STATUS_QUEUED: return "已保存到本机，联网后自动同步"
		STATUS_CLOUD_FAILED: return "已保存到本机，云端同步失败"
		STATUS_LOCAL_FAILED: return "保存失败，请重试"
	return ""

## 统一的保存结果反馈：所有面向玩家的保存提示都走这里，避免各处自定义文案谎报成功。
## with_time: 成功类提示后附本地时间（场景内保存的原有效果）
func notify_result(result: Dictionary, with_time: bool = false) -> void:
	var status := str(result.get("status", STATUS_BLOCKED))
	var text := status_text(status)
	if text.is_empty():
		text = str(result.get("message", "保存失败，请重试"))
	if with_time and status == STATUS_SYNCED:
		text += " " + Time.get_datetime_string_from_system().replace("T", " ")
	if status == STATUS_LOCAL_FAILED:
		if UIManager:
			UIManager.show_warning(text)
	elif UIManager:
		UIManager.show_notification(text)

func _build_save_data() -> void:
	## 从各子系统收集存档数据
	save_data = {
		"save_version": save_version,
		"timestamp": Time.get_unix_time_from_system(),
		"case_id": GameManager.current_case_id,
		"scene_id": GameManager.current_scene_id,
		"difficulty": DifficultyManager.current_difficulty,
		"clue_count": ClueSystem.clue_count,
		"observation_score": StarRatingSystem.observation_score,
		"reasoning_score": StarRatingSystem.reasoning_score,
		"insight_score": StarRatingSystem.insight_score,
		"star_chains": StarRatingSystem.chains.duplicate(),   # v4.0 逐链三维星级（读档恢复用）
		# 推理链结论明细（裁定4）：每条链 per_branch 名称/正确率/星级，供场景八结局「推理链结论」放出。
		# 此前漏存 → 读档后 case_branch_log 为空，结局评价体系缺推理链信息（用户报：读档后评价内容不正确）。
		"case_branch_log": StarRatingSystem.case_branch_log.duplicate(true),
		"scene_state": GameManager.scene_state.duplicate(),   # 场景内运行状态（phase, clue_ids）
		"collected_clues": _get_collected_clues(),             # 通用已收集线索（场景无关单一真相源）
		"case_wall_state": _get_case_wall_state(),             # 案件级推理墙图谱状态（跨场景共享，场景二~八）
		"is_guest": GameManager.is_guest,
		"game_time": 0,  # TODO: 游戏内计时器
		"dialogue_progress": _get_dialogue_progress(),
		"clue_states": _get_clue_states(),
		"unlocked_locations": _get_unlocked_locations(),
		"completed_milestones": _get_completed_milestones(),
		"settings_snapshot": _get_settings_snapshot(),
		"badges": BadgeSystem.get_unlocked_badges() if BadgeSystem else {},
		"endings": EndingSystem.get_all_endings() if EndingSystem else {},
		"progress": ProgressSystem.get_all_progress() if ProgressSystem else {},
		"timeline": TimelineSystem.get_all_entries() if TimelineSystem else {},
		"kb_notes": KnowledgeBaseSystem.get_notes() if KnowledgeBaseSystem else [],
		"kb_favorites": KnowledgeBaseSystem.get_favorites() if KnowledgeBaseSystem else [],
		"tools": ToolSystem.get_persistent_state() if ToolSystem else {},
		"metadata": {
			"version": "0.1.0",
			"platform": OS.get_name(),
			"device_id": OS.get_unique_id() if OS.has_feature("mobile") else "desktop",
		},
	}
	last_save_timestamp = save_data["timestamp"]

# ============ 本地存档 ============

func _write_slot_file(slot: int, data: Dictionary, emit_events: bool = true) -> Dictionary:
	var dir = DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(_user_save_subdir())
	var path = slot_path(slot)
	var file = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return {"error": true, "message": "无法写入本地存档文件: " + path}

	file.store_string(JSON.stringify(data, "\t"))
	file.close()

	if emit_events:
		print("[SaveManager] 本地存档已保存 (槽位 ", slot, "): ", path)
		SystemEventBus.emit_signal("game_saved", "slot_" + str(slot), last_save_timestamp)
		game_saved.emit("slot_" + str(slot), last_save_timestamp)
	last_save_id = "slot_" + str(slot)
	return {"error": false, "save_id": "slot_" + str(slot), "slot": slot, "timestamp": last_save_timestamp}

## 兼容别名：是否存在任意本地存档
func has_local_save() -> bool:
	return has_any_save()

# ============ 云端存档 ============

func _save_to_server() -> Dictionary:
	if not APIManager:
		return {"error": true, "synced": false, "queued": false, "message": "网络模块不可用"}
	if not APIManager.is_online:
		# 离线：本地缓存已由 save_to_slot 写入，这里仅入队等待网络恢复后补传。
		# 队列只在内存里（刷新即丢），所以必须如实回报 queued，不能当作已同步。
		APIManager._queue_request("upload_save", save_data)
		print("[SaveManager] 离线模式，存档已入队等待同步（本地缓存已写入）")
		return {"error": false, "queued": true, "synced": false,
			"save_id": "local_queued", "timestamp": last_save_timestamp}

	var result = await APIManager.upload_save(save_data)

	if result.get("error", true):
		var msg := str(result.get("message", "存档同步失败"))
		save_sync_failed.emit(msg)
		return {"error": true, "queued": false, "synced": false, "message": msg}

	var data = result.get("data", {})
	last_save_id = data.get("save_id", "")

	print("[SaveManager] 云端存档已同步: ", last_save_id)
	SystemEventBus.emit_signal("game_saved", last_save_id, last_save_timestamp)
	game_saved.emit(last_save_id, last_save_timestamp)
	return {"error": false, "queued": false, "synced": true,
		"save_id": last_save_id, "timestamp": last_save_timestamp}

# ============ 读档操作 ============

## 默认读档（无槽位参数）读取槽位 0，保持旧调用方兼容
func load_game(slot: int = 0) -> bool:
	return await load_slot(slot)

## 从指定槽位读取存档。本地缓存优先；本地缺失（Web 端 IndexedDB 随环境重建
## 丢失、换设备、换浏览器）时从云端拉回并落地到本地缓存 —— 云端是权威副本，
## 本地只是加速读档的缓存。
func load_slot(slot: int) -> bool:
	if slot < 0 or slot >= SLOT_COUNT:
		no_save_found.emit()
		return false
	if get_slot_meta(slot).get("exists", false):
		return await _load_slot_file(slot)

	var restored := await _restore_slot_from_server(slot)
	if restored:
		return true
	no_save_found.emit()
	return false

## 拉取云端某槽位的完整存档（失败返回空字典）
func _fetch_slot_from_server(slot: int) -> Dictionary:
	if not APIManager or not APIManager.is_online or not APIManager.has_identity():
		return {}
	var res = await APIManager.get_save_slot(slot)
	if res.get("error", true):
		return {}
	var save = res.get("data", {}).get("save", {})
	return save if save is Dictionary else {}

## 从云端恢复某槽位到本地缓存并载入游戏状态
func _restore_slot_from_server(slot: int) -> bool:
	var save := await _fetch_slot_from_server(slot)
	if save.is_empty():
		return false
	_write_slot_file(slot, save, false)
	_restore_from_dict(save)
	print("[SaveManager] 已从云端恢复存档 (槽位 ", slot, ")")
	SystemEventBus.emit_signal("game_loaded")
	game_loaded.emit("slot_" + str(slot), save.get("case_id", ""))
	return true

## 云端 → 本地同步：把云端**较新**的槽位写回本地缓存。
## 目的：环境重建后本地缓存为空时，读档面板仍能列出并加载云端存档。
## 只更新缓存文件，不改动当前游戏状态（这是同步，不是读档）。
## force=true 时无视节流窗口（网络恢复/登录变化等场景需要立即同步）。
func sync_from_server(force: bool = false) -> Dictionary:
	if not APIManager or not APIManager.is_online or not APIManager.has_identity():
		return {"error": true, "message": "无网络或无身份"}

	var now := int(Time.get_unix_time_from_system())
	if not force and _last_sync_time > 0 and now - _last_sync_time < SYNC_THROTTLE_SEC:
		return {"error": false, "synced": 0, "cached": true}

	var res = await APIManager.get_save_list()
	if res.get("error", true):
		return res
	_last_sync_time = now
	var saves = res.get("data", {}).get("saves", [])
	if not saves is Array:
		return {"error": false, "synced": 0}

	var synced := 0
	for s in saves:
		if not s is Dictionary:
			continue
		var slot := int(s.get("slot", -1))
		if slot < 0 or slot >= SLOT_COUNT:
			continue
		var remote_ts := int(s.get("timestamp", 0))
		var local_meta := get_slot_meta(slot)
		if local_meta.get("exists", false) and int(local_meta.get("timestamp", 0)) >= remote_ts:
			continue    # 本地已是最新，保留本地
		var save := await _fetch_slot_from_server(slot)
		if save.is_empty():
			continue
		_write_slot_file(slot, save, false)
		synced += 1
	if synced > 0:
		print("[SaveManager] 云端存档已同步到本地缓存: ", synced, " 个槽位")
	return {"error": false, "synced": synced}

func _load_slot_file(slot: int) -> bool:
	var path = slot_path(slot)
	if not FileAccess.file_exists(path):
		no_save_found.emit()
		return false

	var file = FileAccess.open(path, FileAccess.READ)
	var text = file.get_as_text()
	file.close()

	var json = JSON.parse_string(text)
	if json:
		_restore_from_dict(json)
		SystemEventBus.emit_signal("game_loaded")
		game_loaded.emit("slot_" + str(slot), json.get("case_id", ""))
		return true

	return false

func _load_from_server() -> bool:
	if not APIManager or not APIManager.is_online:
		return false
	
	var case_id = GameManager.current_case_id
	var result = await APIManager.get_latest_save(case_id)
	
	if result.get("error", true):
		return false
	
	var data = result.get("data", {})
	var save = data.get("save", {})
	if save.is_empty():
		return false
	
	# 云端较新才覆盖本地（按时间戳），避免把进度往回退
	var local_ts = last_save_timestamp
	var server_ts = save.get("timestamp", 0)
	if local_ts > 0 and server_ts > 0 and server_ts < local_ts:
		print("[SaveManager] 云端存档较旧，保留本地缓存")
		return false
	
	_restore_from_dict(save)
	last_save_id = save.get("id", "")
	SystemEventBus.emit_signal("game_loaded")
	game_loaded.emit(last_save_id, save.get("case_id", ""))
	return true

# ============ 数据恢复 ============

func _restore_from_dict(data: Dictionary) -> void:
	GameManager.current_case_id = data.get("case_id", "")
	GameManager.current_scene_id = data.get("scene_id", "")
	if GameManager and "current_slot" in GameManager:
		GameManager.current_slot = data.get("slot", 0)
	# 缺 difficulty 字段的旧档沿用当前难度（新档必含此字段；0 在此不再被误当 EASY 兜底）
	DifficultyManager.set_difficulty(int(data.get("difficulty", DifficultyManager.current_difficulty)))
	StarRatingSystem.observation_score = data.get("observation_score", 0)
	StarRatingSystem.reasoning_score = data.get("reasoning_score", 0)
	StarRatingSystem.insight_score = data.get("insight_score", 0)
	# v4.0 逐链三维星级：优先从存档恢复（保证读档后评分不丢）；否则由聚合分重建单链
	if data.has("star_chains") and not data["star_chains"].is_empty():
		StarRatingSystem.chains = data["star_chains"].duplicate()
	else:
		StarRatingSystem.chains = {}
	# 推理链结论明细：与 chains 同源持久化，避免读档后场景八「推理链结论」段为空（用户报：评价内容不正确）
	if data.has("case_branch_log") and not data["case_branch_log"].is_empty():
		StarRatingSystem.case_branch_log = data["case_branch_log"].duplicate(true)
	else:
		StarRatingSystem.case_branch_log = {}
	last_save_timestamp = data.get("timestamp", 0)
	
	# 恢复其他状态
	if data.has("dialogue_progress"):
		_restore_dialogue_progress(data["dialogue_progress"])
	if data.has("clue_states"):
		_restore_clue_states(data["clue_states"])
	if data.has("unlocked_locations"):
		_restore_unlocked_locations(data["unlocked_locations"])
	if data.has("completed_milestones"):
		_restore_completed_milestones(data["completed_milestones"])
	if data.has("scene_state"):
		GameManager.scene_state = data["scene_state"].duplicate()
		print("[SaveManager] scene_state 已恢复: ", GameManager.scene_state)
	if data.has("collected_clues") and ClueSystem:
		ClueSystem.restore_collected_clues(data["collected_clues"])
		print("[SaveManager] collected_clues 已恢复: ", ClueSystem.count_collected())
	if data.has("case_wall_state") and ClueSystem:
		ClueSystem.case_wall_state = data["case_wall_state"].duplicate(true)
	if data.has("badges") and BadgeSystem:
		BadgeSystem.restore_badges(data["badges"])
	if data.has("endings") and EndingSystem:
		EndingSystem.restore_endings(data["endings"])
	if data.has("progress") and ProgressSystem:
		ProgressSystem.restore_progress(data["progress"])
	if data.has("timeline") and TimelineSystem:
		TimelineSystem.restore_timeline(data["timeline"])
	if data.has("kb_notes") and KnowledgeBaseSystem:
		KnowledgeBaseSystem.restore_notes(data["kb_notes"])
	if data.has("kb_favorites") and KnowledgeBaseSystem:
		KnowledgeBaseSystem.restore_favorites(data["kb_favorites"])
	if data.has("tools") and ToolSystem:
		ToolSystem.restore_state(data["tools"])

# ============ 存档查询 ============

## 获取云端存档列表
func get_cloud_saves() -> Dictionary:
	if not APIManager or not APIManager.is_online:
		return {"error": true, "message": "网络不可用"}
	
	return await APIManager.get_save_list()

## 获取案件进度
func get_case_progress(case_id: String) -> Dictionary:
	if not APIManager or not APIManager.is_online:
		return {"error": true, "message": "网络不可用"}
	
	return await APIManager.get_case_progress(case_id)

## 更新案件进度
func update_case_progress(case_id: String, progress: Dictionary) -> void:
	var cid := case_id.strip_edges()
	if cid.is_empty():
		# 空 caseId 既没有意义、也拼不出有效 URL（会退化成 /api/progress/）→ 直接丢弃
		push_warning("[SaveManager] update_case_progress 缺少 case_id，已跳过")
		return
	if not APIManager:
		return
	if not APIManager.is_online:
		APIManager._queue_request("update_progress", {"case_id": cid, "progress": progress})
		return

	await APIManager.update_case_progress(cid, progress)

# ============ 辅助方法（预留接口） ============

func _get_dialogue_progress() -> Dictionary:
	if DialogueProgress:
		return DialogueProgress.get_dialogue_progress()
	return {}

func _get_clue_states() -> Dictionary:
	if ClueSystem:
		return ClueSystem.get_clue_states()
	return {}

func _get_unlocked_locations() -> Array:
	if MapManager:
		return MapManager.get_unlocked_locations()
	return []

func _get_completed_milestones() -> Array:
	if GameManager:
		return GameManager.get_completed_milestones()
	return []

func _get_collected_clues() -> Array:
	if ClueSystem:
		return ClueSystem.get_collected_clues_snapshot()
	return []

func _get_case_wall_state() -> Dictionary:
	if ClueSystem:
		return ClueSystem.case_wall_state.duplicate(true)
	return {}

func _get_settings_snapshot() -> Dictionary:
	if SettingsManager:
		return SettingsManager.get_all_settings()
	return {}

func _restore_dialogue_progress(data: Dictionary) -> void:
	if DialogueProgress:
		DialogueProgress.restore_dialogue_progress(data)

func _restore_clue_states(data: Dictionary) -> void:
	if ClueSystem:
		ClueSystem.restore_clue_states(data)

func _restore_unlocked_locations(data: Array) -> void:
	if MapManager:
		MapManager.restore_unlocked_locations(data)

func _restore_completed_milestones(data: Array) -> void:
	if GameManager:
		GameManager.restore_milestones(data)
