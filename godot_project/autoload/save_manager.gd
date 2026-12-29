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
signal slot_recovered_from_backup(slot: int)
signal no_save_found
## 存档版本不兼容被拒绝读取（高版本 / 缺迁移步骤）。UI 可监听后给玩家可读提示。
signal save_version_rejected(slot: int, message: String)
## 云端 payload 校验和不匹配（视为损坏，已跳过同步，两边都不覆盖）
signal save_checksum_failed(slot: int, message: String)
## 本页抢不到跨标签页独占锁（另一个标签页在玩），已切换为只读
signal save_blocked_by_tab
## 离线删档留下的墓碑已在云端补删生效（玩家可见提示 + 探针断言用）
signal cloud_delete_completed(slot: int)

# ============ 存档结果状态 ============
# 只用 error 布尔无法区分「真同步成功」与「只存了本机」，是「显示已保存、其实没上云」
# 的根源。所有保存路径统一返回带 status 的结果，UI 按 status 如实提示。
const STATUS_SYNCED := "synced"              # 本地写成功 + 云端同步成功
const STATUS_QUEUED := "queued"              # 本地写成功 + 离线入队（尚未同步）
const STATUS_CLOUD_FAILED := "cloud_failed"  # 本地写成功 + 云端同步失败
const STATUS_LOCAL_FAILED := "local_failed"  # 本地写盘失败
const STATUS_BLOCKED := "blocked"            # 无可保存进度 / 无效槽位

# ============ 存档格式版本 ============
# 写入口一律写 CURRENT_SAVE_VERSION；读档按此值分流：
#   缺字段（老档）→ 视为当前兼容版本，正常读，写回时补上字段
#   == 当前      → 直接读
#   <  当前      → 按版本号逐级走迁移链（_migration_steps）
#   >  当前      → 明确拒绝（不读、不写本地、不上传）
const CURRENT_SAVE_VERSION := 1

## 单份存档 payload 的字节上限（与后端 routes/saves.js 的 MAX_SAVE_BYTES 对齐）。
## 现有真实存档最大约 7KB，512KB 是 70 倍余量；超过直接拒绝，绝不截断（截断=坏档）。
const MAX_SAVE_BYTES: int = 512 * 1024

# ============ 容量预检 ============

## 拿不到剩余空间的平台（Web 无 navigator.storage.estimate / 桌面取不到）：靠 FileAccess 错误码
## 兜底识别空间不足。命中返回 {capacity:true, message}，否则返回 {}。
func _write_error_as_capacity(werr: int) -> Dictionary:
	if werr == ERR_FILE_CANT_WRITE or werr == ERR_OUT_OF_MEMORY:
		return {"capacity": true, "message": "存储空间不足（写入失败，错误码 %d），已保留原存档，请清理空间后重试" % werr}
	return {}

## 当前可用剩余字节；-1 = 取不到（此时不做预检拒绝，退化为写入失败错误码识别）
## _capacity_free_override：-1 走真实探测；-2 强制「取不到」；>=0 直接当作剩余字节（探针注入）
func available_storage_bytes() -> int:
	if _capacity_free_override == -2:
		return -1
	if _capacity_free_override >= 0:
		return _capacity_free_override
	if OS.has_feature("web"):
		return _web_free_bytes
	var d = DirAccess.open("user://")
	if d == null:
		return -1
	var left: int = d.get_space_left()
	return left if left > 0 else -1

func _fmt_bytes(n: int) -> String:
	if n >= 1024 * 1024:
		return "%.1fMB" % (n / 1048576.0)
	if n >= 1024:
		return "%.1fKB" % (n / 1024.0)
	return str(n) + "B"

## 写入前容量预检：剩余空间 < 本次写入大小 × STORAGE_FREE_FACTOR → 提前拒绝
## 返回 {ok, free, need, message}；取不到剩余空间时恒 ok（不误拦）。
func check_storage_capacity(size: int) -> Dictionary:
	var free := available_storage_bytes()
	if free < 0:
		return {"ok": true, "free": free}
	var need := size * STORAGE_FREE_FACTOR
	if free >= need:
		return {"ok": true, "free": free, "need": need}
	var msg := "存储空间不足（剩余约 %s，本次存档需要 %s），已取消保存，请清理空间后重试" % [
		_fmt_bytes(free), _fmt_bytes(need)]
	last_capacity_error = msg
	print("[SaveManager] ", msg)
	save_capacity_insufficient.emit(msg)
	return {"ok": false, "free": free, "need": need, "message": msg}

## Web 端挂上 navigator.storage.estimate() 探针（quota/usage 异步落地到 window 全局）
func _install_web_storage_probe() -> void:
	if not OS.has_feature("web") or not JavaScriptBridge:
		return
	JavaScriptBridge.eval("""
		(function(){
			window.__cozeStorageEstimate = null;
			window.__cozeRefreshStorageEstimate = function(){
				try {
					if (!navigator.storage || !navigator.storage.estimate) { window.__cozeStorageEstimate = null; return; }
					navigator.storage.estimate().then(function(e){
						window.__cozeStorageEstimate = {quota: e.quota || 0, usage: e.usage || 0};
					}).catch(function(){ window.__cozeStorageEstimate = null; });
				} catch (err) { window.__cozeStorageEstimate = null; }
			};
			window.__cozeRefreshStorageEstimate();
		})();
	""", true)

## 启动后把 estimate 读回（promise 异步落地，轮询最多 ~3s）；读不到就保持「未知」
func _read_web_estimate_after_boot() -> void:
	if not OS.has_feature("web") or not JavaScriptBridge:
		return
	for i in 15:
		await get_tree().create_timer(0.2).timeout
		if _read_web_storage_estimate():
			return

## 读回 window.__cozeStorageEstimate → _web_free_bytes（取不到返回 false，保持「未知」）
func _read_web_storage_estimate() -> bool:
	if not OS.has_feature("web") or not JavaScriptBridge:
		return false
	var raw = JavaScriptBridge.eval("JSON.stringify(window.__cozeStorageEstimate || null)", true)
	if raw == null:
		return false
	var txt := str(raw)
	if txt.is_empty() or txt == "null":
		return false
	var e = JSON.parse_string(txt)
	if not e is Dictionary:
		return false
	var quota := int(e.get("quota", 0))
	var usage := int(e.get("usage", 0))
	if quota <= 0:
		return false
	_web_free_bytes = max(0, quota - usage)
	if not _web_estimate_logged:
		_web_estimate_logged = true
		print("[SaveManager] Web 存储估算: 剩余 ", _fmt_bytes(_web_free_bytes), "（已用 ",
			_fmt_bytes(usage), " / 配额 ", _fmt_bytes(quota), "）")
	return true

## 刷新容量估算（仅 Web 生效：调一次 estimate 并等 promise 落地；其它平台立即返回）
func refresh_storage_estimate() -> void:
	if _capacity_free_override >= 0:
		return
	if not OS.has_feature("web") or not JavaScriptBridge:
		return
	JavaScriptBridge.eval("window.__cozeRefreshStorageEstimate && window.__cozeRefreshStorageEstimate();", true)
	for i in 5:
		await get_tree().create_timer(0.04).timeout
		if _read_web_storage_estimate():
			return

## 同步版刷新（给不能 await 的同步调用方，如 web_flush_save）：触发 estimate 刷新并同步读回
## 当前值。返回是否读到估算（promise 还没落地时为 false，缓存值仍是旧的）。
func _refresh_estimate_sync() -> bool:
	if _capacity_free_override >= 0:
		return false
	if not OS.has_feature("web") or not JavaScriptBridge:
		return false
	JavaScriptBridge.eval("window.__cozeRefreshStorageEstimate && window.__cozeRefreshStorageEstimate();", true)
	return _read_web_storage_estimate()

## 仅凭「缓存估算」判定空间不足时返回 true —— 这种拒绝可能是旧缓存误判（Web 的
## _web_free_bytes 靠异步 estimate 刷新），同步写路径应改为真试一次写盘。
func _is_stale_estimate_insufficient(data: Dictionary) -> bool:
	if _capacity_free_override >= 0:
		return false
	if not OS.has_feature("web"):
		return false
	var free := available_storage_bytes()
	if free < 0:
		return false
	var size := JSON.stringify(data, "\t").to_utf8_buffer().size()
	return free < size * STORAGE_FREE_FACTOR

# ============ 跨标签页独占锁（Web Locks API） ============
## 同一个浏览器里开两个标签页同时玩：两边各自写本地（Web 端是 IndexedDB）并各自上传，
## 后写的覆盖先写的，两条进度互相抹掉。Web 端用 navigator.locks 抢独占锁：
##   抢到 → 本页是唯一写入者，锁随页面卸载自动释放
##   抢不到 → 另一个标签页正在玩，本页只读不写（手动/自动/切后台兜底全部跳过）
const TAB_LOCK_NAME := "detective_save_lock"
const TAB_BLOCKED_TEXT := "已在另一个标签页打开，本页不会保存进度"
## 锁状态："pending"（申请中）/ "held" / "unavailable"（被别的标签页占着）/ "unsupported"（无 Web Locks）
var tab_lock_state: String = "unsupported"
## 探针注入用（生产恒为 ""）：强制指定锁状态，便于在无浏览器环境验证「拿不到锁 → 禁写」
var _tab_lock_state_override: String = ""
var last_tab_block_message: String = ""
var _tab_lock_timer: Timer

# ============ 容量预检（剩余空间） ============
## 单份存档大小由 MAX_SAVE_BYTES 管；这里管「总空间」：写盘前先看剩余空间够不够，
## 不够就提前拒绝（可读提示 + 不写盘不上传），而不是等 IndexedDB/磁盘写满才报笼统失败。
## 剩余空间至少要是本次写入大小的 2 倍（留一倍余量，避免写一半把存储写满、连回滚都做不到）。
const STORAGE_FREE_FACTOR: int = 2
## 最近一次容量拒绝的文案（空 = 未发生）
var last_capacity_error: String = ""
## 探针注入用（生产恒为 -1）：>=0 时直接当作可用剩余字节数；-2 强制「取不到剩余空间」
var _capacity_free_override: int = -1
## Web 端 navigator.storage.estimate() 缓存的剩余字节（-1 = 未知/取不到）
var _web_free_bytes: int = -1
var _web_estimate_logged: bool = false
signal save_capacity_insufficient(message)

# ============ 数据 ============

var save_data: Dictionary = {}
var save_version: int = CURRENT_SAVE_VERSION
var last_save_timestamp: int = 0
## 最近一次读/写的存档所对应的服务端权威时间（ISO，来自后端 updated_at）。
## 冲突裁决只认它，不认本机时钟。
var last_server_updated_at: String = ""
var last_save_id: String = ""
var last_save_slot: int = 0

## 把服务端 ISO 时间（"2026-12-19T10:40:06.716Z" / "…+00:00"）解析成 UTC 毫秒；失败返回 0。
static func server_time_ms(iso: String) -> int:
	var s := iso.strip_edges()
	if s.length() < 19:
		return 0
	var secs := int(Time.get_unix_time_from_datetime_string(s.substr(0, 19)))
	var ms := 0
	if s.length() > 20 and s[19] == ".":
		var frac := ""
		var i := 20
		while i < s.length() and s[i] >= "0" and s[i] <= "9":
			frac += s[i]
			i += 1
		ms = int((frac + "000").substr(0, 3))
	if not s.ends_with("Z"):
		var tz := s.find("+", 19)
		if tz < 0:
			tz = s.find("-", 19)
		if tz > 0:
			var sign := 1 if s[tz] == "+" else -1
			var hh := int(s.substr(tz + 1, 2))
			var mm := int(s.substr(tz + 4, 2)) if s.length() >= tz + 6 else 0
			secs -= sign * (hh * 3600 + mm * 60)
	return secs * 1000 + ms

## 展示/排序用的时间（秒）：优先服务端权威时间，老档（无服务端时间）回退客户端 timestamp。
static func effective_timestamp(meta: Dictionary) -> int:
	var st := int(meta.get("server_timestamp", 0))
	return st if st > 0 else int(meta.get("timestamp", 0))

## 最近一次「从备份恢复」的提示文案（探针断言 / UI 复用的唯一真相源）
var last_backup_restore_message: String = ""

## 最近一次「存档版本被拒绝」的可读提示（探针断言用）
var last_save_reject_message: String = ""

## 迁移步骤表：from_version -> Callable(data: Dictionary) -> Dictionary，把 v 的数据升到 v+1。
## 生产链当前为空（版本 1 是首个版本）；以后改存档结构时 register_migration(N, func(d): ...)。
var _migration_steps: Dictionary = {}

## 读档判定的「目标版本」，生产恒等于 CURRENT_SAVE_VERSION。
## 仅探针会临时改大，用来验证多级迁移链按版本号顺序执行。
var _read_target_version: int = CURRENT_SAVE_VERSION

## 探针写盘故障注入（生产恒为 ""）："abort" = 写到一半就中断并留下 .tmp（模拟进程被杀）；
## "corrupt" = 写出的内容截断，走正常校验路径被拦住。
var _fault_inject: String = ""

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
var _syncing: bool = false

# ============ 自动存档（受设置开关 + 节流控制） ============
## 同一会话内两次自动存档至少间隔（秒）：限流预算 200 次/15min，60s 一次最多 15 次/15min
const AUTO_SAVE_THROTTLE_SEC: int = 60
## 巡检间隔（秒）：任何进度变化（线索/星级/笔记/推理墙/转场）最迟一个周期内落盘
const AUTO_SAVE_POLL_SEC: float = 30.0
var _last_auto_save_at: int = 0
var _last_auto_save_sig: String = ""
var _auto_save_running: bool = false
var _auto_save_timer: Timer
## Web 端 JS 回调必须由脚本持有引用，否则会被回收（类型不写 JavaScriptObject：非 Web 构建无此类）
var _web_flush_callback = null

# ============ 游客门禁（产品规则：游客不允许存档） ============
# 游客存档会让玩家产生「进度已保存」的错觉（换设备/清缓存即丢），故产品上禁止存档以鼓励注册。
# 判据只此一处：AuthManager.is_guest()（== 非 LOGGED_IN/REGISTERED），与 _user_namespace() 同源，
# 保证「门禁放行」与「落到用户命名空间」永远一致。上层不要再各写一套 GameManager.is_guest 判据。
const GUEST_BLOCKED_TEXT := "游客模式不支持存档。注册账号后即可保存进度。"

## 仅本次本机保存：离线注册（无令牌）后接续保存用——跳过云端镜像，
## 否则会带着 X-Guest-ID 把进度写进**游客**云端空间，与账号空间错位。
var local_only_once: bool = false

## 最近一次保存的统一状态结果（UI 需要在不改 _do_save 签名的前提下得知真实结果）
var last_save_result: Dictionary = {}

func is_guest_blocked() -> bool:
	return AuthManager != null and AuthManager.is_guest()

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

## 槽位 N 的备份文件路径：写入主档前把上一份合法档留在这里，主档损坏时可回退。
## 只保留最近 1 份（每次写入覆盖），不累积。
func slot_backup_path(slot: int) -> String:
	return SLOT_DIR + _user_namespace() + "/" + SLOT_FILE_PREFIX + str(slot) + ".bak.json"

## 原子写的临时文件路径（写成功并校验通过后才 rename 成主档；失败清理，不留垃圾）
func slot_tmp_path(slot: int) -> String:
	return slot_path(slot) + ".tmp"

## 删除文件（不存在/删不掉都不报错）
func _remove_quiet(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

# ============ 存档版本闸门 ============

## 注册一条迁移步骤：把 from_version 的存档内容升到 from_version + 1（返回新字典）。
func register_migration(from_version: int, step: Callable) -> void:
	_migration_steps[from_version] = step

## 清空迁移步骤（探针注册测试迁移后必须调用，避免污染生产注册表）
func clear_migrations() -> void:
	_migration_steps.clear()

## 读档前的统一版本闸门：本地档与云端 payload 两条路径都过它。
## 返回 {"ok", "data", "reason", "message", "migrated_from", "needs_backfill"}
##   ok=false 时调用方必须：不读、不写本地、不上传，并把 message 提示给玩家。
func _prepare_payload_for_read(data: Dictionary) -> Dictionary:
	var target := _read_target_version
	var has_ver := data.has("save_version") and str(data["save_version"]) != ""
	var ver := int(data["save_version"]) if has_ver else target
	if ver > target:
		return {"ok": false, "reason": "future_version", "migrated_from": ver, "needs_backfill": false,
			"data": {},
			"message": "该存档由更高版本的游戏保存（存档版本 v%d，当前支持 v%d），请更新游戏后再读取" % [ver, target]}
	var out := data.duplicate(true)
	var migrated_from := ver
	var v := ver
	while v < target:
		if not _migration_steps.has(v):
			return {"ok": false, "reason": "no_migration", "migrated_from": ver, "needs_backfill": false,
				"data": {},
				"message": "存档版本 v%d 无法升级到当前版本 v%d（缺少迁移步骤），已保留原文件未改动" % [ver, target]}
		var step: Callable = _migration_steps[v]
		var next = step.call(out)
		if not next is Dictionary:
			return {"ok": false, "reason": "migration_failed", "migrated_from": ver, "needs_backfill": false,
				"data": {},
				"message": "存档迁移失败（v%d → v%d），已保留原文件未改动" % [v, v + 1]}
		out = next
		v += 1
		out["save_version"] = v
	out["save_version"] = target
	if migrated_from < target or not has_ver:
		# 迁移/补版本号改动了内容 → 旧校验和作废，写盘或上传前由 seal_payload() 重算
		out.erase("checksum")
	return {"ok": true, "data": out, "reason": "", "message": "",
		"migrated_from": migrated_from,
		"needs_backfill": (not has_ver) or (migrated_from < target) or (not data.has("checksum"))}

## 拒绝读取时的统一反馈：记录文案 + 打印 + 发信号 + 提示玩家（不碰任何文件/网络）
func _reject_payload_read(slot: int, prep: Dictionary) -> void:
	last_save_reject_message = str(prep.get("message", "存档版本不兼容，无法读取"))
	print("[SaveManager] ", last_save_reject_message)
	save_version_rejected.emit(slot, last_save_reject_message)
	if UIManager:
		UIManager.show_warning(last_save_reject_message)

# ============ 存档完整性（checksum）与大小上限 ============

## 最近一次「校验和不匹配」的可读提示（探针断言 / UI 复用）
var last_checksum_error: String = ""

## 规范化 JSON：字典按 key 排序、数字统一 %.6f、字符串走 JSON 转义。
## 为什么必须规范化：云端 payload 是 jsonb，PostgREST 会把 key 重排、把整数读成浮点，
## 直接对 JSON.stringify 的结果求哈希，本地档与云端 payload 永远算不出同一个值。
func _canonical_json(v) -> String:
	if v == null:
		return "null"
	if v is bool:
		return "true" if v else "false"
	if v is int or v is float:
		# 统一到 3 位小数：float 在 1.7e9（Unix 秒）量级的分辨率约 2.4e-7，
		# 再多的位数会在 JSON 往返时因舍入方向不同而翻脸（哈希不稳）。
		return "%.3f" % float(v)
	if v is String or v is StringName:
		return JSON.stringify(str(v))
	if v is Array:
		var arr_parts := PackedStringArray()
		for item in v:
			arr_parts.append(_canonical_json(item))
		return "[" + ",".join(arr_parts) + "]"
	if v is Dictionary:
		var keys: Array = v.keys()
		keys.sort_custom(func(a, b): return str(a) < str(b))
		var obj_parts := PackedStringArray()
		for k in keys:
			obj_parts.append(JSON.stringify(str(k)) + ":" + _canonical_json(v[k]))
		return "{" + ",".join(obj_parts) + "}"
	return JSON.stringify(str(v))

## 计算 payload 的校验和（不含 checksum 字段本身）：SHA-256 over 规范化 JSON
func compute_checksum(payload: Dictionary) -> String:
	var d := payload.duplicate(true)
	d.erase("checksum")
	return _canonical_json(d).sha256_text()

## 数字归一到 3 位小数（原地）。Godot JSON.stringify 只保留约 14 位有效数字，
## 1.7e9 量级的 float 经文本往返后末位会抖 → 写入前先归一到文本能精确复现的精度，
## 这样校验和在「写前」和「读回后」必然一致。
func _normalize_numbers(v):
	if v is float:
		if is_finite(v) and absf(v) < 1e12:
			return snappedf(v, 0.001)
		return v
	if v is Dictionary:
		for k in v.keys():
			v[k] = _normalize_numbers(v[k])
		return v
	if v is Array:
		for i in v.size():
			v[i] = _normalize_numbers(v[i])
		return v
	return v

## 给 payload 打上校验和（写盘 / 上传前的唯一封口）
func seal_payload(payload: Dictionary) -> Dictionary:
	_normalize_numbers(payload)
	payload["checksum"] = compute_checksum(payload)
	return payload

## 完整性校验：没有 checksum 的老档视为「无校验」放行（向后兼容，不得拒绝）
func verify_payload_checksum(payload: Dictionary) -> bool:
	if payload.is_empty():
		return false
	var stored := str(payload.get("checksum", ""))
	if stored.is_empty():
		return true
	return compute_checksum(payload) == stored

## 内容可用（能读 + 校验通过）：读档/备份/列表/上传统一的判据
func _is_readable_payload(d: Dictionary) -> bool:
	return _is_valid_payload(d) and verify_payload_checksum(d)

## payload 序列化后的字节数（大小上限判据，与后端按 compact JSON 计字节口径一致或更严格）
func payload_bytes(payload: Dictionary) -> int:
	return JSON.stringify(payload).to_utf8_buffer().size()

## 云端 payload 校验失败：只告警，本地不写、云端不回传（两边都不覆盖）
func _cloud_payload_corrupt(slot: int, save: Dictionary) -> bool:
	if verify_payload_checksum(save):
		return false
	# 兼容兜底：老形状响应把服务端信封字段（id / user_id / updated_at）平铺进了 payload 顶层
	# （改动前的 backend storage.js / mock），去掉信封字段复核一次。
	var stripped := save.duplicate(true)
	for k in CLOUD_ENVELOPE_KEYS:
		stripped.erase(k)
	if verify_payload_checksum(stripped):
		return false
	var msg := "云端存档校验和不匹配（槽位 %d），已跳过同步，本地与云端均未改动" % (slot + 1)
	last_checksum_error = msg
	print("[SaveManager] ", msg)
	save_checksum_failed.emit(slot, msg)
	if UIManager:
		UIManager.show_warning(msg)
	return true

## 服务端信封字段（旧形状里平铺在 payload 顶层，不属于 payload 内容、不参与校验和）
const CLOUD_ENVELOPE_KEYS := ["id", "user_id", "updated_at", "created_at"]

## 拆云端返回的存档：payload（校验和覆盖的内容，原样）与信封（服务端元数据 id/updated_at…）
## 新形状：payload 原样平铺 + `_meta`；旧形状（老后端 / mock）：信封字段平铺在顶层 → 剥掉
func _split_cloud_save(raw: Dictionary) -> Dictionary:
	var payload: Dictionary = raw.duplicate(true)
	var meta: Dictionary = {}
	var m = payload.get("_meta", null)
	if m is Dictionary:
		meta = m.duplicate(true)
		payload.erase("_meta")
	else:
		for k in CLOUD_ENVELOPE_KEYS:
			if payload.has(k):
				meta[k] = payload[k]
				payload.erase(k)
	return {"payload": payload, "meta": meta}

# ============ 跨标签页独占锁 ============

func _effective_tab_lock_state() -> String:
	if not _tab_lock_state_override.is_empty():
		return _tab_lock_state_override
	return tab_lock_state

## 本页是否因「另一个标签页在玩」而被禁止写盘/上传
func is_write_blocked_by_tab() -> bool:
	return _effective_tab_lock_state() == "unavailable"

## Web 端申请独占锁（非 Web 平台直接返回，不报错）；无 navigator.locks 的老浏览器降级为不启用锁
func _install_web_tab_lock() -> void:
	if not OS.has_feature("web"):
		return
	if not JavaScriptBridge:
		return
	JavaScriptBridge.eval("""
		(function(){
			window.__cozeSaveLockState = 'pending';
			if (!navigator.locks || !navigator.locks.request) { window.__cozeSaveLockState = 'unsupported'; return; }
			navigator.locks.request(%s, {ifAvailable: true}, function(lock){
				if (!lock) { window.__cozeSaveLockState = 'unavailable'; return; }
				window.__cozeSaveLockState = 'held';
				return new Promise(function(){});   // 一直持有；页面卸载时浏览器自动释放
			}).catch(function(){ window.__cozeSaveLockState = 'unsupported'; });
		})();
	""" % JSON.stringify(TAB_LOCK_NAME), true)
	tab_lock_state = "pending"
	_tab_lock_timer = Timer.new()
	_tab_lock_timer.wait_time = 0.3
	_tab_lock_timer.autostart = true
	_tab_lock_timer.timeout.connect(_poll_web_tab_lock)
	add_child(_tab_lock_timer)
	_poll_web_tab_lock()

func _poll_web_tab_lock() -> void:
	if not OS.has_feature("web") or not JavaScriptBridge:
		return
	var st = JavaScriptBridge.eval("window.__cozeSaveLockState || ''", true)
	_apply_tab_lock_state(str(st))

## 锁状态收敛：一旦变成 unavailable，本页永久只读（不重试抢锁，避免两个标签页来回抢）
func _apply_tab_lock_state(state: String) -> void:
	if state.is_empty() or state == tab_lock_state:
		return
	var was_blocked := tab_lock_state == "unavailable"
	tab_lock_state = state
	if OS.has_feature("web") and JavaScriptBridge:
		# 暴露 Godot 侧已确认的锁状态，便于浏览器端排查（playwright 探针也读它）
		JavaScriptBridge.eval("window.__cozeTabLock = %s;" % JSON.stringify(state), true)
	if state == "unavailable" and not was_blocked:
		last_tab_block_message = TAB_BLOCKED_TEXT
		print("[SaveManager] ", TAB_BLOCKED_TEXT)
		save_blocked_by_tab.emit()
		if UIManager:
			UIManager.show_warning(TAB_BLOCKED_TEXT)

## 读取任意存档文件的 JSON（文件缺失/无法打开/不可解析一律返回 {}）。
## 用 JSON.new().parse() 而不是 JSON.parse_string()：后者解析失败会往控制台喷 ERROR，
## 而"主档损坏、回退备份"是本功能预期会遇到的情况，不该污染日志。
func _read_slot_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {}
	var json = parser.data
	if not json is Dictionary:
		return {}
	return json

## 是否是「可用的存档内容」：能解析且 case_id 非空。
## 空 case_id 是历史缺陷产物（未进案件时被自动存档覆盖），既不能读也不能用来覆盖备份。
func _is_valid_payload(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	return not str(d.get("case_id", "")).strip_edges().is_empty()

## 读取某槽位的有效存档内容：主档优先，主档缺失/损坏/校验和不符/空 case_id 时回退 .bak。
## 返回 {} 表示两个文件都不可用。
func _read_slot_payload(slot: int) -> Dictionary:
	var main := _read_slot_json(slot_path(slot))
	if _is_readable_payload(main):
		return main
	var bak := _read_slot_json(slot_backup_path(slot))
	if _is_readable_payload(bak):
		return bak
	return {}

## 是否存在任意槽位存档（用于「继续游戏」可用性）
func has_any_save() -> bool:
	for i in SLOT_COUNT:
		if get_slot_meta(i).get("exists", false):
			return true
	return false

## 只读读取某槽位供诊断导出用：走与读档同一套校验和校验 + .bak 回退（主档损坏/校验和不符
## 时回退备份），但绝不写盘、不恢复游戏状态、不发事件。两处诊断导出（推理墙 / 侧边栏）共用。
## 返回 {} 表示主档与备份都不可用。
func read_slot_for_diagnostic(slot: int) -> Dictionary:
	if slot < 0 or slot >= SLOT_COUNT:
		return {}
	var main := _read_slot_json(slot_path(slot))
	if _is_readable_payload(main):
		return main
	var bak := _read_slot_json(slot_backup_path(slot))
	if _is_readable_payload(bak):
		print("[SaveManager] 诊断读取：主档不可用，已回退 .bak (槽位 ", slot, ")")
		return bak
	return {}

## 读取单个槽位的摘要信息（不加载完整进度，仅用于列表展示）
## 主档不可用时回退备份：玩家在列表里仍能看到可读的那份存档。
func get_slot_meta(slot: int) -> Dictionary:
	# 游客没有存档空间：历史 saves/guest/ 残留文件与云端 kind=guest 行一律不迁移不删除（数据保护），
	# 但界面上必须「不存在」——否则游客会看到并读回旧档，与「游客不允许存档」的产品规则冲突。
	if is_guest_blocked():
		return {"slot": slot, "exists": false, "timestamp": 0, "scene_id": "", "case_id": "", "difficulty": 0, "label": "", "server_updated_at": "", "server_timestamp": 0, "local_dirty": false}
	var json := _read_slot_payload(slot)
	if json.is_empty():
		return {"slot": slot, "exists": false, "timestamp": 0, "scene_id": "", "case_id": "", "difficulty": 0, "label": "", "server_updated_at": "", "server_timestamp": 0, "local_dirty": false}
	var su := str(json.get("server_updated_at", ""))
	return {
		"slot": slot,
		"exists": true,
		"timestamp": json.get("timestamp", 0),
		"server_updated_at": su,
		"server_timestamp": int(server_time_ms(su) / 1000),
		"local_dirty": bool(json.get("local_dirty", false)),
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
	list.sort_custom(func(a, b): return effective_timestamp(a) > effective_timestamp(b))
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
		var ts := effective_timestamp(meta)
		if ts < oldest_ts:
			oldest_ts = ts
			oldest_slot = i
	return oldest_slot

## 删除指定槽位存档（云端 + 本地主档 / .bak / .tmp 一起删）。
## 顺序必须是「先删云端，成功后才删本地」：反过来一旦云端删除失败，本地已经清空，
## 下次 sync 会把云端那份拉回来，看起来像删不掉。
## 返回 {"error", "slot", "cloud_deleted", "cloud_pending", "local_deleted", "message"}。
## 游客（与存档入口同一门禁）：直接拒绝，不删云端、不删本地、不记墓碑（历史 guest 行不删）。
## 已登录但无身份（无令牌无游客 ID）：云端没有归属空间可删，只删本地。
## 有身份但离线：先删本地并记下墓碑，联网后由 sync 补删云端（否则云端会复活该槽位）。
func clear_slot(slot: int) -> Dictionary:
	if is_guest_blocked():
		return {"error": true, "slot": slot, "cloud_deleted": false, "cloud_pending": false,
			"local_deleted": false, "message": GUEST_BLOCKED_TEXT}
	if slot < 0 or slot >= SLOT_COUNT:
		return {"error": true, "slot": slot, "cloud_deleted": false, "cloud_pending": false,
			"local_deleted": false, "message": "无效存档槽位: " + str(slot)}
	if is_write_blocked_by_tab():
		return {"error": true, "slot": slot, "cloud_deleted": false, "cloud_pending": false,
			"local_deleted": false, "message": TAB_BLOCKED_TEXT}
	var cloud_deleted := false
	var cloud_pending := false
	if APIManager != null and APIManager.has_identity():
		if APIManager.is_online:
			var res = await APIManager.delete_save_slot(slot)
			# 404 = 云端本来就没有这份档（离线存下、还没上传成功过）→ 不算失败，继续删本地
			if res.get("error", true) and int(res.get("code", 0)) != 404:
				var msg := str(res.get("message", "云端存档删除失败"))
				print("[SaveManager] 清除槽位失败 (槽位 ", slot, "): ", msg)
				if UIManager:
					UIManager.show_warning("删除存档失败：" + msg)
				return {"error": true, "slot": slot, "cloud_deleted": false, "cloud_pending": false,
					"local_deleted": false, "message": msg}
			cloud_deleted = not res.get("error", true)
			_mark_pending_cloud_delete(slot, false)
		else:
			_mark_pending_cloud_delete(slot, true)
			cloud_pending = true
	# 删档必须同时清掉该槽位的待补传上传项：否则重试定时器/联网补传会把已删的档重新传回云端，
	# 下次 sync 再从云端拉回本地，删掉的存档「复活」。
	if APIManager != null:
		APIManager.drop_pending_upload(slot)
	var removed := clear_slot_local(slot)
	var msg := "存档已删除"
	if cloud_pending:
		msg = "已删除本地存档；当前离线，云端存档将在联网后删除"
	print("[SaveManager] 已清除槽位 ", slot, "（本地 ", removed, " 个文件，云端删除=", cloud_deleted,
		"，待补删=", cloud_pending, "）")
	return {"error": false, "slot": slot, "cloud_deleted": cloud_deleted, "cloud_pending": cloud_pending,
		"local_deleted": removed > 0, "removed_files": removed, "message": msg}

## 只删本地槽位文件（主档 + .bak + .tmp）。返回删掉的文件数。
## 模拟「本地缓存丢失但云端还在」的场景（如环境重建）时用它，不要用 clear_slot。
## 闸门：只加跨标签页写锁（另一个标签页正在玩时，本页删文件会把它的进度删掉）；
## 不设游客门禁 —— 注册流程要用它清掉游客期的本地临时档，游客清本机缓存无害。
func clear_slot_local(slot: int) -> int:
	if is_write_blocked_by_tab():
		return 0
	var removed := 0
	for path in [slot_path(slot), slot_backup_path(slot), slot_tmp_path(slot)]:
		if FileAccess.file_exists(path):
			if DirAccess.remove_absolute(path) == OK:
				removed += 1
	return removed

## 待补删云端的槽位墓碑（持久化）：离线删档后本地已经没了，若不记下来，
## 下次 sync 会把云端那份拉回来复活槽位。
const PENDING_DELETE_PATH: String = "user://pending_slot_deletes.json"
var _pending_cloud_deletes: Array[int] = []

func _load_pending_cloud_deletes() -> void:
	_pending_cloud_deletes.clear()
	if not FileAccess.file_exists(PENDING_DELETE_PATH):
		return
	var f := FileAccess.open(PENDING_DELETE_PATH, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Array:
		push_warning("[SaveManager] 待补删槽位记录损坏，已忽略: " + PENDING_DELETE_PATH)
		return
	for v in parser.data:
		var s := int(v)
		if s >= 0 and s < SLOT_COUNT and not _pending_cloud_deletes.has(s):
			_pending_cloud_deletes.append(s)

func _save_pending_cloud_deletes() -> void:
	if _pending_cloud_deletes.is_empty():
		_remove_quiet(PENDING_DELETE_PATH)
		return
	var f := FileAccess.open(PENDING_DELETE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("[SaveManager] 待补删槽位记录写盘失败: " + PENDING_DELETE_PATH)
		return
	f.store_string(JSON.stringify(_pending_cloud_deletes))
	f.close()

func _mark_pending_cloud_delete(slot: int, pending: bool) -> void:
	if pending:
		if not _pending_cloud_deletes.has(slot):
			_pending_cloud_deletes.append(slot)
	else:
		_pending_cloud_deletes.erase(slot)
	_save_pending_cloud_deletes()

func is_pending_cloud_delete(slot: int) -> bool:
	return _pending_cloud_deletes.has(slot)

## 待补传队列里的 upload_save 是否已失效：该槽位有墓碑（已删）或本地已无档。
## 命中即应丢弃队列项 —— 否则补传会把已删的存档传回云端，下次 sync 再拉回本地复活槽位。
func is_slot_upload_invalid(slot: int) -> bool:
	if is_pending_cloud_delete(slot):
		return true
	return _read_slot_payload(slot).is_empty()

## 把墓碑里记下的槽位在云端真删掉。删成功/云端本就没有(404)才解除墓碑；
## 删除失败则保留墓碑并跳过该槽位的拉取，避免云端旧档复活已删的槽位。
## 补删生效后发 cloud_delete_completed + 轻提示：玩家离线删的档终于在云端没了。
func _flush_pending_cloud_deletes() -> void:
	if _pending_cloud_deletes.is_empty():
		return
	if APIManager == null or not APIManager.is_online or not APIManager.has_identity():
		return
	for slot in _pending_cloud_deletes.duplicate():
		var res = await APIManager.delete_save_slot(slot)
		if not res.get("error", true) or int(res.get("code", 0)) == 404:
			_mark_pending_cloud_delete(slot, false)
			print("[SaveManager] 已补删云端槽位 ", slot)
			cloud_delete_completed.emit(slot)
			if UIManager:
				UIManager.show_notification("离线删除的存档已在云端删除（槽位 %d）" % (slot + 1))
		else:
			print("[SaveManager] 补删云端槽位失败 (槽位 ", slot, "): ", str(res.get("message", "")))

## 清掉全部待补删云端墓碑（登出/换号时调用：墓碑属于旧身份，不能以新身份去执行删除）。
func clear_pending_cloud_deletes() -> void:
	if _pending_cloud_deletes.is_empty():
		return
	print("[SaveManager] 登出：已清掉 ", _pending_cloud_deletes.size(), " 个待补删云端墓碑")
	_pending_cloud_deletes.clear()
	_save_pending_cloud_deletes()

# ============ 生命周期 ============

func _ready() -> void:
	# 连接认证状态变化
	if AuthManager:
		AuthManager.auth_state_changed.connect(_on_auth_changed)

	# 连接网络状态变化
	if APIManager:
		APIManager.connectivity_changed.connect(_on_connectivity_changed)
		APIManager.upload_retry_succeeded.connect(_on_upload_retry_succeeded)
		APIManager.upload_retry_exhausted.connect(_on_upload_retry_exhausted)
	_load_pending_cloud_deletes()

	# 启动后拉一次云端存档，把云端较新的槽位写回本地缓存。
	# 本地缓存（Web 端 IndexedDB）会随环境重建/换设备消失，
	# 这一步保证玩家重新进入游戏时读档面板仍能看到自己的存档。
	_sync_from_server_deferred()
	_setup_auto_save()
	# 跨标签页独占锁（仅 Web）：抢不到就只读，避免两个标签页互相覆盖进度
	_install_web_tab_lock()
	# 容量预检探针（仅 Web）：navigator.storage.estimate() 的 quota/usage
	_install_web_storage_probe()
	_read_web_estimate_after_boot()

func _sync_from_server_deferred() -> void:
	# 等一帧再发：此时 autoload 之间的连接与网络探测都已就绪
	await get_tree().process_frame
	if APIManager and APIManager.has_identity():
		await sync_from_server()

func _on_auth_changed(_old: int, new_state: int) -> void:
	if new_state != AuthManager.AuthState.LOGGED_IN:
		return
	# 有活跃进度时禁止自动裁决：登录信号链里跑 sync_from_server(true) 会抢在
	# AuthPanel 的二选一对话框之前改写本地槽位（本地较新时还会上传覆盖云端同槽，
	# 云端无 .bak 不可恢复）。此时改由 UI 层在玩家选完后显式调用。
	if has_active_progress():
		return
	# 无活跃进度（主菜单登录）：保持原有行为，登录成功即强制裁决一次云端/本地谁权威。
	# 不依赖 is_online 缓存值，sync_from_server(true) 会先真正探测再比较时间戳。
	# await 只让出帧，不阻塞登录流程的 UI。
	await sync_from_server(true)

## 是否存在「尚未落到账号里」的活跃进度：正在某个案件场景里玩（该场景提供 _do_save），
## 或已进入案件。用于决定登录成功时能否自动同步——有活跃进度就必须先让玩家选。
func has_active_progress() -> bool:
	if GameManager and not str(GameManager.current_case_id).strip_edges().is_empty():
		return true
	var tree := get_tree()
	var scene: Node = tree.current_scene if tree else null
	return scene != null and scene.has_method("_do_save")

func _on_connectivity_changed(online: bool) -> void:
	if not online:
		return
	# 先按原顺序补传队列（本地 → 云端），再裁决云端是否覆盖本地：
	# 顺序反了会把刚存的进度用云端旧档盖掉。
	if APIManager.get_pending_count() > 0:
		print("[SaveManager] 网络恢复，尝试同步待处理存档")
		await APIManager.flush_pending()
	if APIManager.has_identity():
		await sync_from_server(true)

# ============ 存档操作 ============

## 保存游戏
## 设计：本地缓存文件（user://save_game.json）是会话内读档的权威来源，
## 每次存档都先写本地；注册用户在线时再同步到云端（云端异常不影响本地已存）。
## 这样无论网络/后端如何波动，存档→读档一定闭环（符合「存/读档是通用功能」原则）。
## 默认存档入口（无槽位参数）：写**当前活跃槽位**，不硬编码槽位 0。
## 玩家从槽位 1/2 读档继续玩时（_restore_from_dict 已回写 current_slot），
## 退出前保存 / 徽章持久化 / 网络恢复同步都走这里；硬写 0 会静默覆盖
## 另一条进度线（本地槽位与云端 UNIQUE(user_id,slot) 一起被覆盖）。
## current_slot 非法才回退自动选槽；新开游戏默认 current_slot=0，与旧行为一致。
func save_game() -> Dictionary:
	return await save_to_slot(_active_slot())

## 保存到指定槽位（0..SLOT_COUNT-1）。本地槽位文件为权威；有身份时再镜像云端。
## 返回结构（所有保存路径一致）：
##   status       : STATUS_* 五种之一
##   error        : true 仅表示「本地没有成功写入」（cloud_failed/queued 都是 false）
##   local_saved  : 本地槽位是否写入成功
##   synced       : 云端是否真的同步成功
##   queued       : 是否因离线/无网入队等待同步
##   text         : 可直接展示给玩家的文案
func save_to_slot(slot: int) -> Dictionary:
	# 游客门禁（唯一收口点）：不写盘、不上传。所有上层保存入口（场景 _do_save /
	# 侧栏 / 徽章 / 设置退出前存档）都会落到这里，因此行为天然统一。
	# 内部同步链路（_sync_body / _upload_local_slot / _write_slot_file）不经过本函数，
	# 不会因为这道门禁被打断。
	if is_guest_blocked():
		return _status_result(STATUS_BLOCKED, {}, GUEST_BLOCKED_TEXT)
	# 另一个标签页持有独占锁：本页只读，不写盘、不上传（所有保存入口都落到这里）
	if is_write_blocked_by_tab():
		return _status_result(STATUS_BLOCKED, {}, TAB_BLOCKED_TEXT)
	if slot < 0 or slot >= SLOT_COUNT:
		return _status_result(STATUS_BLOCKED, {}, "无效存档槽位: " + str(slot))
	_build_save_data()
	# 尚未进入任何案件（主菜单/登录界面）时没有进度可存：写下去会用空数据
	# 覆盖玩家真实存档，上传也会被后端以 400「缺少 case_id」拒绝。
	if str(save_data.get("case_id", "")).strip_edges().is_empty():
		return _status_result(STATUS_BLOCKED, {}, "尚未进入案件，没有可保存的进度")
	save_data["slot"] = slot
	last_save_slot = slot
	# 继承该槽位上一份的服务端时间作为「基线」：离线保存时它是 sync 裁决的基准，
	# 上传成功后由 _stamp_server_time() 更新为新的服务端时间。
	save_data["server_updated_at"] = str(_read_slot_json(slot_path(slot)).get("server_updated_at", ""))
	save_data["local_dirty"] = true

	# 1) 始终写入本地槽位（权威副本）
	# Web 端先刷一次 navigator.storage.estimate()，让容量预检拿到最新的剩余空间
	await refresh_storage_estimate()
	var local_res = _write_slot_file(slot, save_data)
	if local_res.get("error", true):
		var failed := _status_result(STATUS_LOCAL_FAILED, local_res, str(local_res.get("message", "本地存档写入失败")))
		# 容量不足要原样把原因告诉玩家（「存储空间不足…」），不能被笼统的「保存失败，请重试」盖掉
		if bool(local_res.get("capacity", false)):
			failed["text"] = str(local_res.get("message", ""))
		return failed
	# 该槽位此前被离线删过档：玩家又往这里存了新进度 → 墓碑作废（否则联网补删会把新档删掉）
	if is_pending_cloud_delete(slot):
		_mark_pending_cloud_delete(slot, false)

	# 2) 有可用身份（登录令牌 **或** 游客 ID）时同步到云端（仅作镜像，失败不影响本地）。
	#    ⚠️ 判据必须是 has_identity() 而不是「非游客」：客户端可能处于
	#    「自认已登录、却没有任何凭据」的状态（注册接口未返回令牌 / 会话已被降级），
	#    此时发出的 POST /api/saves 既无 Authorization 也无 X-Guest-ID，
	#    后端只能回 401「未提供认证令牌」——功能没变好，只多一条控制台红字。
	if local_only_once:
		# 离线注册：只有本机身份，没有令牌。此时上传会带 X-Guest-ID 落到游客云端空间，
		# 与账号空间错位，故只存本机并如实回报 queued（联网登录后由 sync 补传）。
		local_only_once = false
		return _status_result(STATUS_QUEUED, local_res, "已保存到本机，联网登录后自动同步")
	if APIManager == null or not APIManager.has_identity():
		return _status_result(STATUS_CLOUD_FAILED, local_res, "尚无可用身份，云端同步不可用")

	# 离线态先立即重探一次：后端可能已恢复而 is_online 还停在上次探测结果，
	# 否则本可直传的存档会被塞进队列，还要等下一次连通性变化才补传。
	if not APIManager.is_online:
		await APIManager.probe_now()

	var server_res = await _save_to_server()
	if not server_res.get("error", true):
		var merged := local_res.duplicate()
		for k in ["save_id", "timestamp", "updated_at"]:
			if server_res.has(k):
				merged[k] = server_res[k]
		# 服务端已受理：把服务端权威时间写回本地槽位，本地内容不再算 dirty
		if not server_res.get("queued", false) and not str(server_res.get("updated_at", "")).is_empty():
			var stamp_res := _stamp_server_time(slot, str(server_res["updated_at"]))
			if stamp_res.get("error", true):
				# 云端已收下但本地没写上服务端时间（本地仍 dirty）→ 不能宣称完全同步；
				# 下次 sync 会按服务端时间裁决，由云端权威覆盖自愈。
				var warn_msg := "已上传云端，但本地同步状态写回失败，下次同步会自动校正"
				var partial := _status_result(STATUS_QUEUED, merged, warn_msg)
				partial["text"] = warn_msg
				partial["stamp_failed"] = true
				last_save_result = partial
				return partial
			merged["server_updated_at"] = server_res["updated_at"]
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
	last_save_result = res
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
	# 游客被门禁拦下：统一走带「立即注册」入口的提示（P0-2）。
	# 注意顺序——必须在 status_text 之前分流，否则会退化成一条没有入口的普通文本横幅。
	# 徽章等静默调用方（badge_system._persist）不调用本函数，因此不会被弹窗打扰。
	if status == STATUS_BLOCKED and is_guest_blocked():
		if UIManager:
			UIManager.show_guest_save_prompt()
		return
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

# ============ 自动存档 / 退出兜底 ============

## 接上自动存档：定时巡检（覆盖线索/星级/笔记等不单独发信号的变化）+ 关键节点信号。
## 游客静默跳过、开关关闭跳过、60s 节流、进度无变化不写 —— 全部收口在 auto_save()。
func _setup_auto_save() -> void:
	_auto_save_timer = Timer.new()
	_auto_save_timer.wait_time = AUTO_SAVE_POLL_SEC
	_auto_save_timer.autostart = true
	_auto_save_timer.timeout.connect(func(): auto_save("periodic"))
	add_child(_auto_save_timer)
	if SystemEventBus:
		SystemEventBus.case_completed.connect(func(_cid, _stars): auto_save("case_completed"))
		SystemEventBus.progress_updated.connect(func(_cid, _c, _t, _r): auto_save("progress"))
	_install_web_exit_hooks()

## 自动存档唯一入口。返回与 save_to_slot 同结构；被跳过时 {"skipped": true, "reason": ...}。
## 三重闸门：开关（SettingsManager.auto_save_enabled）→ 游客（静默，不弹提示）→ 60s 节流。
## 「进度确有变化」用存档 payload 指纹判断（去掉 timestamp 等易变字段），没变就不写盘。
func auto_save(reason: String = "auto") -> Dictionary:
	if _auto_save_running:
		return {"error": false, "skipped": true, "reason": "running"}
	if is_guest_blocked():
		return {"error": false, "skipped": true, "reason": "guest"}
	if is_write_blocked_by_tab():
		return {"error": false, "skipped": true, "reason": "other_tab"}
	if SettingsManager and not bool(SettingsManager.get_setting("auto_save_enabled")):
		return {"error": false, "skipped": true, "reason": "disabled"}
	if not has_active_progress():
		return {"error": false, "skipped": true, "reason": "no_progress"}
	var now := int(Time.get_unix_time_from_system())
	if _last_auto_save_at > 0 and now - _last_auto_save_at < AUTO_SAVE_THROTTLE_SEC:
		return {"error": false, "skipped": true, "reason": "throttled"}
	var sig := _progress_signature()
	if not _last_auto_save_sig.is_empty() and sig == _last_auto_save_sig:
		return {"error": false, "skipped": true, "reason": "unchanged"}
	_auto_save_running = true
	var res: Dictionary = await save_game()
	_auto_save_running = false
	# 本地写成功（含云端失败的 cloud_failed/queued）才算这次自动存档完成；
	# 本地写失败要保留节流窗口为 0，下个周期重试。被 BLOCKED（无案件）也记一次，避免每周期空转。
	var status := str(res.get("status", ""))
	if not res.get("error", true) or status == STATUS_BLOCKED:
		_last_auto_save_at = now
		_last_auto_save_sig = sig
		print("[SaveManager] 自动存档 (", reason, ") status=", status, " 槽位 ", int(res.get("slot", last_save_slot)))
	return res

## 进度指纹：用存档 payload 去掉易变字段后哈希；空 case_id 时返回空串。
func _progress_signature() -> String:
	var keep_ts := last_save_timestamp
	var keep_data := save_data
	_build_save_data()
	var d := save_data.duplicate(true)
	for k in ["timestamp", "server_updated_at", "local_dirty", "metadata"]:
		d.erase(k)
	var sig := JSON.stringify(d).sha256_text()
	last_save_timestamp = keep_ts
	save_data = keep_data
	return sig

## Web 端：切后台 / 关页兜底保存。本地同步落盘，上传用 fetch(keepalive) 尽力而为。
## （sendBeacon 带不了 Authorization 头，不用它。）非 Web 平台直接返回，不报错。
func _install_web_exit_hooks() -> void:
	if not OS.has_feature("web"):
		return
	if not JavaScriptBridge:
		return
	_web_flush_callback = JavaScriptBridge.create_callback(_on_web_hidden)
	# 把回调挂到 window 上，再由页面层监听 visibilitychange(hidden) / pagehide 触发
	JavaScriptBridge.eval("""
		(function(){
			if (window.__cozeFlushHooksInstalled) return;
			window.__cozeFlushHooksInstalled = true;
			var fire = function(){ try { if (window.__cozeFlushSave) window.__cozeFlushSave(); } catch (e) {} };
			document.addEventListener('visibilitychange', function(){ if (document.visibilityState === 'hidden') fire(); });
			window.addEventListener('pagehide', fire);
		})();
	""", true)
	var win = JavaScriptBridge.get_interface("window")
	if win:
		win.__cozeFlushSave = _web_flush_callback

## JS 回调入口（visibilitychange hidden / pagehide）
func _on_web_hidden(_args = null) -> void:
	print("[SaveManager] Web 切后台/关页事件触发兜底保存")
	web_flush_save("web_hidden")

## 切后台 / 关页时的兜底保存：本地同步写盘 + keepalive fetch 上传（尽力而为）。
## 受 auto_save_enabled 开关约束（关掉就不自动存）；游客静默跳过。
## 返回与 save_to_slot 同结构；被跳过时 {"skipped": true, "reason": ...}。
func web_flush_save(reason: String = "web_flush") -> Dictionary:
	if is_guest_blocked():
		return {"error": false, "skipped": true, "reason": "guest"}
	if is_write_blocked_by_tab():
		return {"error": false, "skipped": true, "reason": "other_tab"}
	if SettingsManager and not bool(SettingsManager.get_setting("auto_save_enabled")):
		return {"error": false, "skipped": true, "reason": "disabled"}
	if not has_active_progress():
		return {"error": false, "skipped": true, "reason": "no_progress"}
	var slot := _active_slot()
	# 该槽位已删（离线删档墓碑在身）：不许把已删档再写回/传回去复活
	if is_pending_cloud_delete(slot):
		print("[SaveManager] 切后台兜底保存跳过：槽位 ", slot, " 已删除待补删云端")
		return {"error": false, "skipped": true, "reason": "pending_delete"}
	_build_save_data()
	if str(save_data.get("case_id", "")).strip_edges().is_empty():
		return {"error": false, "skipped": true, "reason": "no_case"}
	save_data["slot"] = slot
	save_data["server_updated_at"] = str(_read_slot_json(slot_path(slot)).get("server_updated_at", ""))
	save_data["local_dirty"] = true
	last_save_slot = slot
	# 容量判定前刷新一次估算：_web_free_bytes 是上次读到的缓存值（别处刚腾出空间就过期），
	# 只用缓存值会误拒。本函数是同步的（页面卸载期等不了异步定时器）→ 触发刷新并同步读回；
	# 读不到新值且旧缓存仍判不足时不凭旧缓存硬拒，让写盘真试一次（真写不进去由
	# _write_slot_file 的写错误路径按容量失败如实报错）。
	_refresh_estimate_sync()
	var skip_capacity := _is_stale_estimate_insufficient(save_data)
	var local_res := _write_slot_file(slot, save_data, false, false, skip_capacity)
	if local_res.get("error", true):
		var failed := _status_result(STATUS_LOCAL_FAILED, local_res, str(local_res.get("message", "本地存档写入失败")))
		if bool(local_res.get("capacity", false)):
			failed["text"] = str(local_res.get("message", ""))
		return failed
	_last_auto_save_at = int(Time.get_unix_time_from_system())
	_last_auto_save_sig = _progress_signature()
	var uploaded := _web_keepalive_upload(save_data)
	print("[SaveManager] 切后台/关页兜底保存 (", reason, ") 槽位 ", slot, " 已落盘，上传=", uploaded)
	return _status_result(STATUS_SYNCED if uploaded else STATUS_QUEUED, local_res,
		"" if uploaded else "已保存到本机")

## 用浏览器原生 fetch(keepalive) 尽力把存档发出去：页面正在卸载，Godot 的 HTTPRequest 来不及完成。
func _web_keepalive_upload(payload: Dictionary) -> bool:
	if not OS.has_feature("web") or not JavaScriptBridge:
		return false
	if not APIManager or not APIManager.is_online or APIManager.auth_token.is_empty():
		return false
	var url := str(APIManager.base_url).rstrip("/") + "/api/saves"
	var js := "(function(){try{fetch(%s,{method:'POST',keepalive:true,headers:{'Content-Type':'application/json','Authorization':'Bearer '+%s},body:%s});return true;}catch(e){return false;}})();" % [
		JSON.stringify(url), JSON.stringify(APIManager.auth_token), JSON.stringify(JSON.stringify(payload))]
	var r = JavaScriptBridge.eval(js, true)
	return bool(r)

## 退出游戏（Web reload / 桌面 quit）前的最后一次保存：仅登录且确有活跃进度时存。
## 返回 save_to_slot 同结构；跳过时 {"skipped": true, "reason": ...}。
func save_before_exit() -> Dictionary:
	if AuthManager == null or not AuthManager.is_authenticated():
		return {"error": false, "skipped": true, "reason": "guest"}
	if is_write_blocked_by_tab():
		return {"error": false, "skipped": true, "reason": "other_tab"}
	if not has_active_progress():
		return {"error": false, "skipped": true, "reason": "no_progress"}
	return await save_game()

## 当前活跃槽位：优先 GameManager.current_slot（读档后已回写），非法时自动选槽
func _active_slot() -> int:
	if GameManager and GameManager.current_slot >= 0 and GameManager.current_slot < SLOT_COUNT:
		return GameManager.current_slot
	return pick_auto_slot()

# ============ 数据收集 ============

func _build_save_data() -> void:
	## 从各子系统收集存档数据
	save_data = {
		"save_version": CURRENT_SAVE_VERSION,
		# 整秒：后端把 timestamp 列化为整数秒（storage.js），带小数的 payload 经后端往返后
		# 会让校验和对不上（云端档被误判损坏）→ 客户端只写整秒，往返无损。
		"timestamp": int(Time.get_unix_time_from_system()),
		# 服务端权威时间：写入成功后由 _stamp_server_time() 回填；裁决只认它，不认本机 timestamp
		"server_updated_at": "",
		# 本地内容是否尚未被服务端确认（离线保存 / 上传失败时为 true）
		"local_dirty": true,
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

## 原子写本地槽位：写临时文件 → flush/close → 校验能解析 → rename 覆盖主档。
## 覆盖前把上一份**合法**旧档转存 .bak.json（保留原语义）：主档写坏/写不进去时
## 旧档仍在 .bak 里；写失败时主档保持原样，临时文件清理干净，不会留下半截 JSON。
## skip_backup=true：不把当前主档转存 .bak（_stamp_server_time 这种「同进度补写时间戳」
## 用它，否则 .bak 会被覆盖成同进度，回退上一份存档的能力就没了）。
## skip_capacity_precheck=true：跳过基于缓存估算的容量预检（Web 兜底保存用，见 web_flush_save）。
func _write_slot_file(slot: int, data: Dictionary, emit_events: bool = true,
		skip_backup: bool = false, skip_capacity_precheck: bool = false) -> Dictionary:
	if is_write_blocked_by_tab():
		return {"error": true, "message": TAB_BLOCKED_TEXT}
	# 写盘前重算校验和：_stamp_server_time / _with_server_stamp 都会改内容，
	# 校验和必须与落盘内容一致，否则下次读档会把自己的档判成损坏。
	seal_payload(data)
	var text := JSON.stringify(data, "\t")
	var size := text.to_utf8_buffer().size()
	if size > MAX_SAVE_BYTES:
		return {"error": true, "message": "存档内容过大（%dKB，上限 %dKB），已拒绝保存" % [
			int(ceil(size / 1024.0)), MAX_SAVE_BYTES / 1024]}
	# 容量预检（总空间）：剩余空间不够就提前拒绝，不写盘、不碰原档、不上传
	if not skip_capacity_precheck:
		var cap := check_storage_capacity(size)
		if not cap.get("ok", true):
			return {"error": true, "capacity": true, "message": str(cap.get("message", ""))}
	var dir = DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(_user_save_subdir())
	var path = slot_path(slot)
	var tmp = slot_tmp_path(slot)
	# 覆盖写之前先把上一份**合法**旧档留成 .bak.json：
	# 主档一旦写成空档/半截内容（12-11 的丢档就是这样），还有一份可回退。
	# 只备份合法档 → 主档本来就是损坏/空档时不会把好的备份冲掉。
	if not skip_backup:
		_backup_slot_file(slot)
	# 上次崩溃可能遗留 .tmp：先清掉，避免残留/误用
	_remove_quiet(tmp)

	var file = FileAccess.open(tmp, FileAccess.WRITE)
	if not file:
		return {"error": true, "message": "无法写入本地存档临时文件: " + tmp}

	# 探针故障注入（生产恒为 ""）：模拟进程在写临时文件途中被杀 —— 只写一半就返回，
	# 临时文件留在磁盘上，主档完全没被碰过。
	if _fault_inject == "abort":
		file.store_string(text.substr(0, max(1, int(text.length() / 2))))
		file.close()
		return {"error": true, "message": "本地存档写入中断（故障注入 abort）"}
	# 截断内容走正常校验路径：必须被解析校验拦住，主档不动
	var payload_text := text
	if _fault_inject == "corrupt":
		payload_text = text.substr(0, max(1, int(text.length() / 2)))
	file.store_string(payload_text)
	file.flush()
	var werr := file.get_error()
	file.close()
	if werr != OK:
		_remove_quiet(tmp)
		var space := _write_error_as_capacity(werr)
		if not space.is_empty():
			var space_msg := str(space.get("message", ""))
			last_capacity_error = space_msg
			print("[SaveManager] ", space_msg)
			save_capacity_insufficient.emit(space_msg)
			return {"error": true, "capacity": true, "message": space_msg}
		return {"error": true, "message": "本地存档写入失败(" + str(werr) + "): " + path}

	# 写入后校验：临时文件必须能正常解析成非空字典且校验和自洽，坏的绝不能顶替主档
	var written := _read_slot_json(tmp)
	if written.is_empty() or not _is_readable_payload(written):
		_remove_quiet(tmp)
		return {"error": true, "message": "本地存档校验失败（内容无法解析或校验和不符），已保留原存档"}

	# rename 覆盖主档。Godot 的 rename_absolute 在部分平台（Windows）目标已存在时会失败，
	# 失败则先删目标再重试一次（旧档已在 .bak 里，最坏情况也有备份可回退）
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		_remove_quiet(tmp)
		return {"error": true, "message": "本地存档替换失败(" + str(err) + "): " + path}

	if OS.has_feature("web") and JavaScriptBridge:
		JavaScriptBridge.eval("window.__cozeRefreshStorageEstimate && window.__cozeRefreshStorageEstimate();", true)
	if emit_events:
		print("[SaveManager] 本地存档已保存 (槽位 ", slot, "): ", path)
		SystemEventBus.emit_signal("game_saved", "slot_" + str(slot), last_save_timestamp)
		game_saved.emit("slot_" + str(slot), last_save_timestamp)
	last_save_id = "slot_" + str(slot)
	return {"error": false, "save_id": "slot_" + str(slot), "slot": slot, "timestamp": last_save_timestamp}

## 把当前主档复制为 .bak.json（仅在主档合法时执行，且每次覆盖旧备份 = 只留最近 1 份）。
## 主档写入失败时不会被调用之后的任何步骤影响，备份内容保持上一份合法档。
func _backup_slot_file(slot: int) -> void:
	var src := slot_path(slot)
	if not _is_readable_payload(_read_slot_json(src)):
		return
	var dst := slot_backup_path(slot)
	var err := DirAccess.copy_absolute(src, dst)
	if err != OK:
		push_warning("[SaveManager] 存档备份失败(" + str(err) + "): " + dst)

## 兼容别名：是否存在任意本地存档
func has_local_save() -> bool:
	return has_any_save()

# ============ 云端存档 ============

func _save_to_server() -> Dictionary:
	if not APIManager:
		return {"error": true, "synced": false, "queued": false, "message": "网络模块不可用"}
	if is_write_blocked_by_tab():
		return {"error": true, "synced": false, "queued": false, "message": TAB_BLOCKED_TEXT}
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
		# 可重试错误（网络失败/超时/5xx/429）入队并做有限次退避重试，不再"失败一次就丢"；
		# 400/401/403 等语义性拒绝不入队（401 由 APIManager 清令牌走 auth_expired 流程）。
		if APIManager.is_retryable_error(result):
			APIManager._queue_request("upload_save", save_data)
			APIManager.start_upload_retry()
			print("[SaveManager] 云端同步失败（可重试，已入队重试）: ", msg)
		else:
			print("[SaveManager] 云端同步失败（不可重试，不入队）: ", msg)
		save_sync_failed.emit(msg)
		return {"error": true, "queued": false, "synced": false, "message": msg}

	var data = result.get("data", {})
	last_save_id = data.get("save_id", "")
	# 直传成功：清掉该槽位可能残留的待补传项，否则下次 flush 会把旧档盖回新档
	APIManager.drop_pending_upload(int(save_data.get("slot", 0)))

	print("[SaveManager] 云端存档已同步: ", last_save_id)
	SystemEventBus.emit_signal("game_saved", last_save_id, last_save_timestamp)
	game_saved.emit(last_save_id, last_save_timestamp)
	return {"error": false, "queued": false, "synced": true,
		"save_id": last_save_id, "timestamp": last_save_timestamp,
		"updated_at": str(data.get("updated_at", ""))}

## 重试/补传上传成功：把槽位状态从 cloud_failed / queued 如实回写为 synced 并记下服务端时间。
## 仅当本地槽位仍是这次上传的那份（timestamp 相同）才回填——本地已被更新进度覆盖时，
## 旧上传的服务端时间不能盖到新档上（否则新档被误判为已同步）。
func _on_upload_retry_succeeded(slot: int, updated_at: String, payload_timestamp: float) -> void:
	var local := _read_slot_json(slot_path(slot))
	if local.is_empty():
		await _undo_resurrected_upload(slot)
		return
	if absf(float(local.get("timestamp", 0.0)) - payload_timestamp) > 0.001:
		print("[SaveManager] 补传成功但本地槽位已是更新内容，不回填服务端时间 (槽位 ", slot, ")")
		return
	if not updated_at.is_empty():
		var stamp_res := _stamp_server_time(slot, updated_at)
		if stamp_res.get("error", true):
			# 本地没写上服务端时间（仍 dirty）→ 不翻 synced：下次 sync 由云端权威覆盖自愈
			print("[SaveManager] 补传成功但服务端时间未写回本地，状态不翻 synced (槽位 ", slot, "): ",
				str(stamp_res.get("message", "")))
			return
		last_server_updated_at = updated_at
	# 补传成功：cloud_failed（重试成功）与 queued（离线存档联网补传）都要如实翻成 synced，
	# 否则 UI 会一直停在「联网后自动同步」。翻转后发与在线成功一致的 game_saved 信号刷新 UI。
	var flipped := false
	if not last_save_result.is_empty() and int(last_save_result.get("slot", -1)) == slot:
		var prev := str(last_save_result.get("status", ""))
		if prev == STATUS_CLOUD_FAILED or prev == STATUS_QUEUED:
			var fixed := last_save_result.duplicate()
			fixed["status"] = STATUS_SYNCED
			fixed["synced"] = true
			fixed["queued"] = false
			fixed["error"] = false
			fixed["local_saved"] = true
			fixed["text"] = status_text(STATUS_SYNCED)
			if not updated_at.is_empty():
				fixed["server_updated_at"] = updated_at
			if str(fixed.get("save_id", "")) == "local_queued":
				fixed["save_id"] = "slot_" + str(slot)
			last_save_result = fixed
			flipped = true
	print("[SaveManager] 补传成功，槽位状态回到 synced (槽位 ", slot, ")")
	if flipped:
		var sid := str(last_save_result.get("save_id", "slot_" + str(slot)))
		var ts := int(float(local.get("timestamp", 0.0)))
		SystemEventBus.emit_signal("game_saved", sid, ts)
		game_saved.emit(sid, ts)

## 补传成功但本地槽位已不存在（玩家在上传 in-flight 期间删了档）：云端这次写入会把已删槽位复活，
## 立刻补删云端行；补删失败或没有身份则记墓碑，交给下次 sync 的补删流程兜底。
func _undo_resurrected_upload(slot: int) -> void:
	if APIManager == null or not APIManager.has_identity():
		_mark_pending_cloud_delete(slot, true)
		return
	var res = await APIManager.delete_save_slot(slot)
	if not res.get("error", true) or int(res.get("code", 0)) == 404:
		_mark_pending_cloud_delete(slot, false)
		print("[SaveManager] 补传成功但本地档已删，已补删云端槽位 ", slot)
	else:
		_mark_pending_cloud_delete(slot, true)
		print("[SaveManager] 补传成功但本地档已删，云端补删失败已记墓碑 (槽位 ", slot, "): ",
			str(res.get("message", "")))

## 重试耗尽：如实告知，不假装成功（状态仍是 cloud_failed，队列保留待联网恢复补传）
func _on_upload_retry_exhausted(attempts: int, slot: int) -> void:
	var msg := "云端同步失败：已重试 %d 次仍未成功，联网后会自动补传" % attempts
	print("[SaveManager] ", msg, " (槽位 ", slot, ")")
	save_sync_failed.emit(msg)
	if UIManager and not is_guest_blocked():
		UIManager.show_warning(msg)

## 把服务端权威时间写回本地槽位并清掉 dirty 标记（不上传、不发事件）。
## 存档里的 timestamp 仍是客户端时间（老档/展示兼容），裁决一律用 server_updated_at。
## 写盘不备份（skip_backup）：这一步内容没变、只补时间戳，把 .bak 覆盖成同进度会
## 毁掉「回退上一份存档」的能力。
## 返回 {error, message}：写盘失败时本地仍 dirty，调用方不得宣称「完全同步」
## （下次 sync 按服务端时间裁决，云端权威覆盖自愈）。
func _stamp_server_time(slot: int, server_updated_at: String) -> Dictionary:
	var json := _read_slot_json(slot_path(slot))
	if json.is_empty():
		return {"error": true, "message": "本地槽位不存在，无法写回服务端时间"}
	json["server_updated_at"] = server_updated_at
	json["local_dirty"] = false
	var keep_id := last_save_id
	var wr := _write_slot_file(slot, json, false, true)
	last_save_id = keep_id
	if wr.get("error", true):
		var msg := "服务端时间写回本地失败 (槽位 %d): %s" % [slot, str(wr.get("message", ""))]
		push_warning("[SaveManager] " + msg)
		return {"error": true, "message": msg}
	return {"error": false, "message": ""}

## 云端来的存档落地前打上服务端时间戳（本地不再 dirty）
func _with_server_stamp(save: Dictionary, updated_at: String = "") -> Dictionary:
	var out := save.duplicate(true)
	var stamp := updated_at
	if stamp.is_empty():
		stamp = str(save.get("updated_at", ""))
	out["server_updated_at"] = stamp
	out["local_dirty"] = false
	return out

# ============ 读档操作 ============

## 默认读档（无槽位参数）读取槽位 0，保持旧调用方兼容
func load_game(slot: int = 0) -> bool:
	return await load_slot(slot)

## 从指定槽位读取存档。本地缓存优先；本地缺失（Web 端 IndexedDB 随环境重建
## 丢失、换设备、换浏览器）时从云端拉回并落地到本地缓存 —— 云端是权威副本，
## 本地只是加速读档的缓存。
func load_slot(slot: int) -> bool:
	# 游客没有存档可读（产品规则：游客不允许存档）：不发请求、不写本地、不报错。
	# 与 get_slot_meta 的游客分支保持一致，避免「列表里没有、却仍能从云端拉回」的漏洞。
	if is_guest_blocked():
		no_save_found.emit()
		return false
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

## 以云端为准载入某槽位：跳过本地缓存，直接拉云端并落地（覆盖本地前旧档进 .bak）。
## 供登录时玩家明确选择「载入云端进度」用 —— load_slot() 是本地优先，本地有同槽
## 文件时根本不会请求云端，拿到的可能是本机旧副本。
func load_slot_from_cloud(slot: int) -> bool:
	if is_guest_blocked():
		return false
	if slot < 0 or slot >= SLOT_COUNT:
		return false
	return await _restore_slot_from_server(slot)

## 拉取云端某槽位的完整存档（失败返回空字典）
func _fetch_slot_from_server(slot: int) -> Dictionary:
	if not APIManager or not APIManager.is_online or not APIManager.has_identity():
		return {}
	# 该槽位已被玩家删除、只是云端还没来得及删（离线删档）→ 不许拉回来复活
	if is_pending_cloud_delete(slot):
		return {}
	var res = await APIManager.get_save_slot(slot)
	if res.get("error", true):
		return {}
	var raw = res.get("data", {}).get("save", {})
	if not raw is Dictionary or raw.is_empty():
		return {}
	# 返回 {"payload": 原样 payload, "meta": 服务端信封}
	return _split_cloud_save(raw)

## 从云端恢复某槽位到本地缓存并载入游戏状态
func _restore_slot_from_server(slot: int) -> bool:
	var fetched := await _fetch_slot_from_server(slot)
	if fetched.is_empty():
		return false
	var save: Dictionary = fetched.get("payload", {})
	var meta: Dictionary = fetched.get("meta", {})
	# 云端 payload 走同一套版本闸门：高版本拒绝（不写本地、不覆盖本地档）
	var prep := _prepare_payload_for_read(save)
	if not prep.get("ok", false):
		_reject_payload_read(slot, prep)
		return false
	# 校验和不符 = 云端档已损坏：不写本地（本地那份好的不被覆盖）、也不回传
	if _cloud_payload_corrupt(slot, save):
		return false
	var stamped := _with_server_stamp(prep["data"], str(meta.get("updated_at", "")))
	_note_restore_write(slot, _write_slot_file(slot, stamped, false))
	_restore_from_dict(stamped)
	print("[SaveManager] 已从云端恢复存档 (槽位 ", slot, ")",
		"" if last_restore_persisted else "（未落盘：" + last_restore_warning + "）")
	SystemEventBus.emit_signal("game_loaded")
	game_loaded.emit("slot_" + str(slot), str(save.get("case_id", "")))
	return true

## 最近一次读档是否成功落盘（false = 已载入内存但未落盘：只读标签页 / 写盘失败）
var last_restore_persisted: bool = true
## 最近一次读档未落盘的原因（空 = 已落盘）
var last_restore_warning: String = ""

## 读档落盘结果统一收口：写盘失败不许静默吞掉（只读标签页「不落盘但可读」语义保留）。
func _note_restore_write(slot: int, wr: Dictionary) -> void:
	if not wr.get("error", true):
		last_restore_persisted = true
		last_restore_warning = ""
		return
	last_restore_persisted = false
	if is_write_blocked_by_tab():
		last_restore_warning = "只读标签页：存档已载入内存但未落盘（槽位 %d）" % (slot + 1)
		print("[SaveManager] ", last_restore_warning)
		return
	last_restore_warning = "存档已载入内存但未落盘（槽位 %d）：%s" % [slot + 1, str(wr.get("message", ""))]
	push_warning("[SaveManager] " + last_restore_warning)

## 云端 ↔ 本地同步（双向，按**服务端时间**裁决谁权威，不信本机时钟）。
## 目的：环境重建后本地缓存为空时读档面板仍能列出并加载云端存档；反过来本地更新
## 而云端落后（或云端压根没有）时把本地推上去，避免本地进度被静默丢弃。
## 冲突规则见 _resolve_sync_conflict()：比较的是后端返回的 updated_at（服务端时间）
## 与本地记下的 server_updated_at，玩家把系统时间调早/调晚都不影响胜负。
## force=true 时无视节流窗口、且不信 is_online 缓存（登录后/网络恢复需要立即裁决）。
func sync_from_server(force: bool = false) -> Dictionary:
	# 游客整条云链路关闭：游客云端档案已不可见（get_slot_meta 恒不存在），再同步只会
	# 把 kind=guest 的历史行写回本地缓存，制造「看得见但读不到」的脏状态。
	if is_guest_blocked():
		return {"error": false, "synced": 0, "uploaded": 0, "skipped": true, "message": "游客不参与云端同步"}
	# 另一个标签页在玩：本页只读不写，同步（会写本地缓存 + 上传）整条跳过
	if is_write_blocked_by_tab():
		return {"error": false, "synced": 0, "uploaded": 0, "skipped": true, "reason": "other_tab", "message": TAB_BLOCKED_TEXT}
	# 重入保护：force 路径里的 probe_now() 会把 is_online 翻成 true，从而触发
	# connectivity_changed → _on_connectivity_changed → 再进本函数。不挡住的话
	# 两轮同步会并行跑（各自拉一次列表再各自上传），把「谁权威」裁决彻底搅乱。
	if _syncing:
		return {"error": false, "synced": 0, "uploaded": 0, "skipped": true}
	_syncing = true
	var res := await _sync_body(force)
	_syncing = false
	return res

func _sync_body(force: bool) -> Dictionary:
	if not APIManager or not APIManager.has_identity():
		return {"error": true, "message": "无身份"}
	if not APIManager.is_online:
		if not force:
			return {"error": true, "message": "离线"}
		# 强制同步前先真正探测一次：后端可能刚恢复，而 is_online 还停在上次探测结果上
		var ok: bool = await APIManager.probe_now()
		if not ok:
			return {"error": true, "message": "离线"}

	var now := int(Time.get_unix_time_from_system())
	if not force and _last_sync_time > 0 and now - _last_sync_time < SYNC_THROTTLE_SEC:
		return {"error": false, "synced": 0, "cached": true}

	# 离线删档留下的墓碑先在云端真删掉：否则下面会把云端那份拉回来复活槽位
	await _flush_pending_cloud_deletes()

	var res = await APIManager.get_save_list()
	if res.get("error", true):
		return res
	_last_sync_time = now
	var saves = res.get("data", {}).get("saves", [])
	if not saves is Array:
		return {"error": false, "synced": 0, "uploaded": 0, "failed": 0}

	var remote_slots := {}
	var synced := 0
	var uploaded := 0
	var failed := 0
	for s in saves:
		if not s is Dictionary:
			continue
		var slot := int(s.get("slot", -1))
		if slot < 0 or slot >= SLOT_COUNT:
			continue
		remote_slots[slot] = true
		# 墓碑没补删成功（云端仍在）时跳过该槽位：既不能拉回来复活，也不能把本地旧档再传上去
		if is_pending_cloud_delete(slot):
			continue
		var remote_updated := str(s.get("updated_at", ""))
		var local_meta := get_slot_meta(slot)
		if local_meta.get("exists", false):
			var decision := _resolve_sync_conflict(local_meta, remote_updated, int(s.get("timestamp", 0)))
			if decision == "local":
				if await _upload_local_slot(slot):
					uploaded += 1
				continue
			if decision == "same":
				# 老档（无 server_updated_at）内容与云端一致时顺手补上服务端时间，下次起走服务端时间裁决
				if str(local_meta.get("server_updated_at", "")).is_empty() and not remote_updated.is_empty():
					_stamp_server_time(slot, remote_updated)
				continue
		var fetched := await _fetch_slot_from_server(slot)
		if fetched.is_empty():
			continue
		var save: Dictionary = fetched.get("payload", {})
		var remote_updated_at := str(fetched.get("meta", {}).get("updated_at", ""))
		# 云端副本也要过版本闸门：更高版本的云端档不往本地落（不覆盖本地、不计 synced）
		var prep := _prepare_payload_for_read(save)
		if not prep.get("ok", false):
			_reject_payload_read(slot, prep)
			continue
		# 校验和不符 = 云端档损坏：跳过该槽位（本地不写、也不把本地档传上去覆盖）
		if _cloud_payload_corrupt(slot, save):
			continue
		var wr := _write_slot_file(slot, _with_server_stamp(prep["data"], remote_updated_at), false)
		if wr.get("error", true):
			# 写盘失败（容量不足/只读/IO）不能算「已同步」：计入 failed，不标该槽位为已同步
			failed += 1
			push_warning("[SaveManager] 云端存档写入本地失败 (槽位 %d): %s" % [slot, str(wr.get("message", ""))])
			continue
		synced += 1

	# 云端没有、本地有：自动上传本地，不让本地进度在换设备/清缓存后凭空消失
	for i in SLOT_COUNT:
		if remote_slots.has(i):
			continue
		if not get_slot_meta(i).get("exists", false):
			continue
		if await _upload_local_slot(i):
			uploaded += 1

	if synced > 0:
		print("[SaveManager] 云端存档已同步到本地缓存: ", synced, " 个槽位")
	if uploaded > 0:
		print("[SaveManager] 本地存档已上传云端: ", uploaded, " 个槽位")
	if failed > 0:
		print("[SaveManager] 云端存档写入本地失败: ", failed, " 个槽位（未计入已同步）")
	return {"error": false, "synced": synced, "uploaded": uploaded, "failed": failed}

## 冲突裁决（逐槽位，只比服务端时间）：返回 "local"（上传本地）/ "remote"（覆盖本地）/ "same"。
##   本地 dirty（本地有服务端还没收到的新进度）：
##     云端仍停在本地基线（remote == 本地 server_updated_at）或无基线 → 本地赢
##     云端在基线之后又被别的设备写过（remote > 基线）→ 云端赢（本地旧档进 .bak）
##   本地不 dirty（本地内容 == 云端在 local 时刻的内容）：
##     remote > local → 云端赢；remote < local → 本地赢；相等 → 不动
## 老档（没有 server_updated_at，改动前的存档）退回旧的客户端 timestamp 比较，保持兼容；
## 首次同步后会被补上服务端时间，之后不再依赖本机时钟。
func _resolve_sync_conflict(local_meta: Dictionary, remote_updated: String, remote_legacy_ts: int) -> String:
	var remote_ms := server_time_ms(remote_updated)
	var local_ms := server_time_ms(str(local_meta.get("server_updated_at", "")))
	if remote_ms <= 0 or local_ms <= 0:
		var lt := int(local_meta.get("timestamp", 0))
		if remote_legacy_ts > lt:
			return "remote"
		if remote_legacy_ts < lt:
			return "local"
		return "same"
	if bool(local_meta.get("local_dirty", false)):
		return "remote" if remote_ms > local_ms else "local"
	if remote_ms > local_ms:
		return "remote"
	if remote_ms < local_ms:
		return "local"
	return "same"

## 把本地槽位内容推上云端（本地权威的方向）。
## 离线 → 入队等补传；在线但服务端拒绝 → 只提示不排队（重试无意义且会污染队列）。
func _upload_local_slot(slot: int) -> bool:
	if is_write_blocked_by_tab():
		return false
	var payload := _read_slot_payload(slot)
	if not _is_valid_payload(payload):
		return false
	# 本地档同样过版本闸门：高版本 / 不可迁移的档不得上传覆盖云端
	var prep := _prepare_payload_for_read(payload)
	if not prep.get("ok", false):
		_reject_payload_read(slot, prep)
		return false
	payload = prep["data"]
	payload["slot"] = slot
	seal_payload(payload)   # 迁移/补字段后校验和要重算，否则云端存的是过期 checksum
	# 客户端 512KB 预检（与服务端 413 对齐）：超限直接给明确错误，不发请求、不入队
	var payload_size := JSON.stringify(payload, "\t").to_utf8_buffer().size()
	if payload_size > MAX_SAVE_BYTES:
		var too_big := "存档过大（%dKB，超过上限 %dKB），未上传" % [
			int(ceil(payload_size / 1024.0)), MAX_SAVE_BYTES / 1024]
		print("[SaveManager] ", too_big, " (槽位 ", slot, ")")
		save_sync_failed.emit(too_big)
		return false
	var res = await APIManager.upload_save(payload)
	if not res.get("error", true):
		var su := str(res.get("data", {}).get("updated_at", ""))
		if not su.is_empty():
			var stamp_res := _stamp_server_time(slot, su)
			if stamp_res.get("error", true):
				print("[SaveManager] 本地存档已上传云端，但服务端时间未写回本地 (槽位 ", slot, "): ",
					str(stamp_res.get("message", "")))
		APIManager.drop_pending_upload(slot)
		print("[SaveManager] 本地存档已上传云端 (槽位 ", slot, ")")
		return true
	var msg := str(res.get("message", "存档上传失败"))
	if not APIManager.is_online or APIManager.is_retryable_error(res):
		APIManager._queue_request("upload_save", payload)
		if APIManager.is_online:
			APIManager.start_upload_retry()
	else:
		save_sync_failed.emit(msg)
	return false

func _load_slot_file(slot: int) -> bool:
	var main_raw := _read_slot_json(slot_path(slot))
	var json: Dictionary = {}
	var recovered := false
	var prep: Dictionary = {}
	# 判定顺序：版本闸门优先于完整性校验 —— 更高版本/缺迁移步骤的档要给出「版本」提示，
	# 而不是被当成损坏去回退 .bak（低版本逻辑读高版本档会静默丢字段）。
	if _is_valid_payload(main_raw):
		var main_prep := _prepare_payload_for_read(main_raw)
		if not main_prep.get("ok", false):
			_reject_payload_read(slot, main_prep)
			return false
		if verify_payload_checksum(main_raw):
			json = main_prep["data"]
			prep = main_prep
		else:
			print("[SaveManager] 存档校验和不匹配，按损坏处理 (槽位 ", slot, "): ", slot_path(slot))
	if json.is_empty():
		# 主档缺失/损坏/校验和不符/空 case_id：回退备份，并把备份写回主档自愈
		var bak_raw := _read_slot_json(slot_backup_path(slot))
		if _is_valid_payload(bak_raw):
			var bak_prep := _prepare_payload_for_read(bak_raw)
			if not bak_prep.get("ok", false):
				_reject_payload_read(slot, bak_prep)
				return false
			if verify_payload_checksum(bak_raw):
				json = bak_prep["data"]
				prep = bak_prep
				recovered = true
			else:
				print("[SaveManager] 备份存档校验和不匹配，无法恢复 (槽位 ", slot, ")")
	if json.is_empty():
		no_save_found.emit()
		return false

	if recovered:
		# 写入时主档不合法 → 不会用坏的它覆盖 .bak，备份仍完好
		_note_restore_write(slot, _write_slot_file(slot, json, false))
		_notify_backup_recovery(slot)
	elif bool(prep.get("needs_backfill", false)):
		# 老档（缺 save_version / 缺 checksum）或迁移后的档：写回本地补上字段，进度内容不动
		_note_restore_write(slot, _write_slot_file(slot, json, false))
	else:
		last_restore_persisted = true
		last_restore_warning = ""

	_restore_from_dict(json)
	SystemEventBus.emit_signal("game_loaded")
	game_loaded.emit("slot_" + str(slot), json.get("case_id", ""))
	return true

## 「已从备份恢复」提示：主档损坏属于玩家必须知情的事，统一文案 + 信号（探针断言用）
func _notify_backup_recovery(slot: int) -> void:
	last_backup_restore_message = "已从备份恢复（槽位 %d）" % (slot + 1)
	print("[SaveManager] ", last_backup_restore_message)
	slot_recovered_from_backup.emit(slot)
	if UIManager:
		UIManager.show_notification(last_backup_restore_message)

func _load_from_server() -> bool:
	if not APIManager or not APIManager.is_online:
		return false
	
	var case_id = GameManager.current_case_id
	var result = await APIManager.get_latest_save(case_id)
	
	if result.get("error", true):
		return false
	
	var data = result.get("data", {})
	var raw = data.get("save", {})
	if not raw is Dictionary or raw.is_empty():
		return false
	var split := _split_cloud_save(raw)
	var save: Dictionary = split.get("payload", {})
	var meta: Dictionary = split.get("meta", {})
	var slot_i := int(meta.get("slot", save.get("slot", 0)))
	var prep := _prepare_payload_for_read(save)
	if not prep.get("ok", false):
		_reject_payload_read(slot_i, prep)
		return false
	if _cloud_payload_corrupt(slot_i, save):
		return false
	save = prep["data"]

	# 云端较新才覆盖本地（按服务端时间），避免把进度往回退
	var local_ms := server_time_ms(last_server_updated_at)
	var server_ms := server_time_ms(str(meta.get("updated_at", "")))
	if local_ms > 0 and server_ms > 0 and server_ms < local_ms:
		print("[SaveManager] 云端存档较旧，保留本地缓存")
		return false
	
	_restore_from_dict(save)
	last_save_id = str(meta.get("id", ""))
	SystemEventBus.emit_signal("game_loaded")
	game_loaded.emit(last_save_id, save.get("case_id", ""))
	return true

# ============ 数据恢复 ============

func _restore_from_dict(data: Dictionary) -> bool:
	var prep := _prepare_payload_for_read(data)
	if not prep.get("ok", false):
		last_save_reject_message = str(prep.get("message", "存档版本不兼容，无法读取"))
		return false
	data = prep["data"]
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
	last_server_updated_at = str(data.get("server_updated_at", data.get("updated_at", "")))
	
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
	return true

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
	# 游客门禁（与 save_to_slot 同一判据）：游客没有可归属的进度空间，直调也不许写 /api/progress
	if is_guest_blocked():
		print("[SaveManager] ", GUEST_BLOCKED_TEXT, "（update_case_progress 已跳过）")
		return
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
