extends Node

## AuthManager — 认证管理器
## 管理游客模式与注册用户的认证流程
## 对接后端 /api/auth/* 端点

enum AuthState {
	GUEST,
	REGISTERING,
	REGISTERED,
	LOGGED_IN
}

var current_auth_state: AuthState = AuthState.GUEST
var user_data: Dictionary = {}
var session_token: String = ""
## 令牌续期用的 refresh_token（与 token 同存于 user://session.json）。
## 空串 = 不可刷新（旧 session.json 没有该字段、离线登录、游客）——401 直接降级重新登录。
var session_refresh_token: String = ""

## 启动时从 session.json 恢复的令牌是否尚未经服务端校验（见 _verify_restored_session）
var _session_pending_verify: bool = false

# 离线本地账号存储（无后端时可用，密码以 SHA256 哈希保存，不存明文）
const ACCOUNTS_PATH: String = "user://accounts.json"
# 记住「上次登录的本地账号」的邮箱，便于下次启动自动恢复会话（避免重载后退化为游客而串档）
const SESSION_PATH: String = "user://session.json"

# ============ 信号 ============

signal auth_state_changed(old_state: int, new_state: int)
signal registration_success(user_id: String, username: String)
signal login_success(user_id: String, username: String)
signal login_failed(error: String)
signal registration_failed(error: String)
signal guest_session_created(guest_id: String)
## 登录状态因令牌失效被降级为游客（供 UI 提示"请重新登录"）
signal session_expired(message: String)

# ============ 生命周期 ============

func _ready() -> void:
	# 连接网络状态变化
	if APIManager:
		APIManager.connectivity_changed.connect(_on_connectivity_changed)
		# 令牌被服务端拒绝（401）时统一降级，避免带着失效令牌请求所有接口
		APIManager.auth_expired.connect(_on_auth_expired)
		# 令牌续期成功 → 把新令牌写回 session.json，保持内存态与磁盘一致
		APIManager.token_refreshed.connect(_on_token_refreshed)
	
	# 关键修复：自动恢复上次登录的本地账号会话。
	# 若不恢复，重载/重启后 AuthManager 会退化为游客(guest)，导致存档落入共享
	# user://saves/guest/ 命名空间，出现「不同用户互相看到彼此存档」的串档问题。
	_restore_session()
	
	# Web 端：请求浏览器将本站存储(IndexedDB，含账号/存档)标记为持久化，
	# 防止被浏览器自动清理而导致「账号/存档被删除」（用户数据绝不可丢失）。
	if OS.has_feature("web") and JavaScriptBridge:
		JavaScriptBridge.eval("if(navigator.storage && navigator.storage.persist){navigator.storage.persist();}", false)
	
	# 尝试自动创建游客会话（仅游客态）
	_init_guest_session.call_deferred()

func _init_guest_session() -> void:
	## 自动初始化游客会话（不阻塞启动流程）
	if current_auth_state != AuthState.GUEST:
		return          # 已登录/待校验的会话态下不要去建游客会话
	if APIManager and APIManager.is_online:
		var result = await APIManager.create_guest_session()
		if not result.get("error", true):
			print("[AuthManager] 自动创建游客会话成功")

func _on_connectivity_changed(online: bool) -> void:
	if not online:
		return
	# 启动时从本地缓存的会话恢复的令牌，必须**先向服务端确认仍然有效**，
	# 才能维持「已登录」。否则一旦该令牌已失效（过期 / 后端换过 JWT_SECRET），
	# 客户端会带着它请求所有接口 —— 而带 Authorization 头时后端的游客回退会被跳过
	# （见 middleware/auth.js），结果是全站 401 且客户端永远不会自愈。
	if _session_pending_verify:
		_verify_restored_session()
		return
	if current_auth_state == AuthState.GUEST and APIManager.guest_id == "":
		_init_guest_session()

## 校验启动时恢复的令牌（GET /api/auth/me）
## 该接口刻意做成「恒 200 + valid 字段」而不是 401 —— 令牌无效是可预期的正常结果，
## 若返回 401，浏览器控制台每次启动都会留一条红字 "Failed to load resource: 401"，
## 用户会误以为程序坏了。
## valid=true → 保持登录态；valid=false → 清会话降级游客；网络异常 → 保留待校验。
func _verify_restored_session() -> void:
	if not _session_pending_verify:
		return
	var res = await APIManager.get_current_user()
	if res.get("error", true):
		# 网络层就没成功（离线/超时）：保留待校验状态，下次联网再验。
		# 绝不能在此清会话 —— 那会误杀一个本来有效的登录。
		print("[AuthManager] 会话校验暂时无法完成（网络异常），保留待校验状态")
		return
	_session_pending_verify = false
	var identity: Dictionary = res.get("data", {})
	if bool(identity.get("valid", false)):
		print("[AuthManager] 在线会话校验通过: ", identity.get("email", user_data.get("email", "")))
		return
	# 令牌可能只是 access_token 过期：有 refresh_token 时先续期一次，成功即保持登录态
	if APIManager and APIManager.has_refresh_token():
		var refreshed: bool = await APIManager.refresh_auth_token()
		if refreshed:
			print("[AuthManager] 在线会话已通过 refresh_token 续期，保持登录态")
			return
	print("[AuthManager] 服务端判定本地令牌已失效 → 降级为游客")
	handle_auth_expired()

## 令牌失效的统一降级：清令牌、清记住的会话、回到游客。
## 幂等：已是游客且无令牌时直接返回。
func _on_auth_expired() -> void:
	handle_auth_expired()

func handle_auth_expired() -> void:
	if APIManager:
		APIManager.auth_token = ""
		APIManager.refresh_token = ""
	session_token = ""
	session_refresh_token = ""
	_session_pending_verify = false
	var was_authenticated := current_auth_state != AuthState.GUEST
	if was_authenticated:
		current_auth_state = AuthState.GUEST
		user_data.clear()
		if GameManager:
			GameManager.is_guest = true
			# 清掉上一个账号的内存态进度，避免降级为游客后接着玩、换号登录时把它的
			# 星级/线索/笔记/徽章写进新存档。正在场景里玩时不清：令牌过期不等于放弃
			# 这一局，此刻清空会当场抹掉未保存的进度；换号仍有登录二选一对话框把关。
			if SaveManager == null or not SaveManager.has_active_progress():
				GameManager.clear_save()
		_clear_session()
		auth_state_changed.emit(AuthState.LOGGED_IN, current_auth_state)
		print("[AuthManager] 登录状态已失效（令牌被服务端拒绝），已降级为游客")
		session_expired.emit("登录已过期，请重新登录")
	else:
		_clear_session()
	# 降级后按游客身份建立会话，保证后续接口仍可用
	if APIManager and APIManager.is_online and APIManager.guest_id == "":
		_init_guest_session()

## 令牌续期成功（APIManager 单飞刷新后广播）：同步内存态并写回 session.json
func _on_token_refreshed(token: String, refresh_token: String) -> void:
	session_token = token
	session_refresh_token = refresh_token
	if APIManager:
		APIManager.refresh_token = refresh_token
	_save_session()

# ============ 状态查询 ============

func is_guest() -> bool:
	return current_auth_state == AuthState.GUEST

func is_authenticated() -> bool:
	return current_auth_state == AuthState.LOGGED_IN or current_auth_state == AuthState.REGISTERED

func get_user_id() -> String:
	if is_authenticated():
		return user_data.get("id", "")
	return APIManager.guest_id if APIManager else ""

func get_username() -> String:
	if is_authenticated():
		return user_data.get("username", "侦探")
	return "游客侦探"

## 当前身份的稳定归属键：离线队列项按此归属，登录过期降级游客 / 换号后
## 不拿新身份去重放旧身份排队的存档写入（见 APIManager.flush_pending）。
## 登录用户用邮箱（登录、恢复会话、续期后都不变）；游客用稳定 guest_id。
func current_owner_key() -> String:
	if is_authenticated():
		var email := str(user_data.get("email", ""))
		return "user:" + email if email != "" else "user:"
	if APIManager and APIManager.guest_id != "":
		return "guest:" + APIManager.guest_id
	return ""

# ============ 注册流程 ============

## 注册新用户
func register(username: String, email: String, password: String, phone: String = "") -> void:
	var prev_state = current_auth_state
	current_auth_state = AuthState.REGISTERING
	auth_state_changed.emit(prev_state, current_auth_state)
	
	user_data = {
		"username": username,
		"email": email,
		"phone": phone,
	}
	
	if APIManager and APIManager.is_online:
		var result = await APIManager.register_user(email, password, username, phone)
		if not result.get("error", true):
			var body: Dictionary = result.get("data", {})
			_on_registration_success(body.get("user", {}), str(body.get("token", "")), str(body.get("refresh_token", "")))
		else:
			_on_auth_failed("register", result.get("message", "注册失败"))
	else:
		# 离线模式：写入本地账号（SHA256 哈希，无明文），无需后端
		var res = _register_local(username, email, password, phone)
		if res.get("error", true):
			_on_auth_failed("register", res.get("message", "注册失败"))
		else:
			_on_registration_success({"id": res.get("id"), "username": username, "email": email})

## 注册成功处理。token 为服务端签发（注册即登录）；离线注册时为空。
## ⚠️ 若拿不到令牌却把 is_guest 置 false，客户端就会「自认注册用户、却无任何凭据」：
##    save_to_slot 会按注册用户去镜像云端存档 → 请求既无 Authorization 也无
##    X-Guest-ID → 后端 401「未提供认证令牌」。故此处必须显式区分两种情况。
func _on_registration_success(user: Dictionary, token: String = "", refresh_token: String = "") -> void:
	var prev_state = current_auth_state
	current_auth_state = AuthState.REGISTERED
	
	user_data.merge(user, true)  # 覆盖式合并：重新登录后切换到新账号，避免停留在旧账号 id（串档根因）
	session_refresh_token = refresh_token if token != "" else ""
	if token != "":
		session_token = token
		if APIManager:
			APIManager.set_auth_session(token, session_refresh_token)
	else:
		# 离线/无令牌注册：保留本地账号身份（用于本地存档命名空间，防串档），
		# 但不具备云端能力 —— 云端调用一律由 has_auth_token() 拦下。
		session_token = ""
		if APIManager:
			APIManager.refresh_token = ""
		print("[AuthManager] 注册成功但未获得令牌（离线模式），本次不具备云端同步能力")
	# 防御：Web 构建中 GameManager 单例若尚未就绪，赋值时抛错会阻断下方信号发射，
	# 导致面板永久卡在“正在提交…”。先判空再访问。
	if GameManager:
		GameManager.is_guest = false
	_save_session()  # 记住本次登录，便于下次启动自动恢复（防串档/账号消失）

	auth_state_changed.emit(prev_state, current_auth_state)
	registration_success.emit(user.get("id", ""), user.get("username", ""))
	SystemEventBus.emit_signal("user_registered")
	
	print("[AuthManager] 注册成功: ", user.get("username", ""))

# ============ 登录流程 ============

## 登录已有账户
func login(email: String, password: String) -> void:
	if APIManager and APIManager.is_online:
		var result = await APIManager.login_user(email, password)
		if not result.get("error", true):
			_on_login_success(result.get("data", {}))
		else:
			_on_auth_failed("login", result.get("message", "登录失败"))
	else:
		# 离线模式：校验本地账号
		var res = _login_local(email, password)
		if res.get("error", true):
			_on_auth_failed("login", res.get("message", "登录失败"))
		else:
			# ⚠️ 离线登录没有服务端令牌，token 必须留空（旧代码写死 "local"，
			# 存进 session.json 后下次启动会被当成有效令牌恢复 → 全站 401）
			_on_login_success({"user": res.get("user", {}), "token": ""})

func _on_login_success(data: Dictionary) -> void:
	var prev_state = current_auth_state
	current_auth_state = AuthState.LOGGED_IN
	
	var user = data.get("user", {})
	user_data.merge(user, true)  # 覆盖式合并：重新登录后切换到新账号（避免停留在旧账号 id → 串档）
	session_token = data.get("token", "")
	session_refresh_token = str(data.get("refresh_token", "")) if session_token != "" else ""
	if APIManager:
		APIManager.set_auth_session(session_token, session_refresh_token)
	if GameManager:
		GameManager.is_guest = false
	_save_session()  # 记住本次登录，便于下次启动自动恢复（防串档/账号消失）

	auth_state_changed.emit(prev_state, current_auth_state)
	login_success.emit(user.get("id", ""), user.get("username", ""))
	SystemEventBus.emit_signal("user_logged_in")
	
	print("[AuthManager] 登录成功: ", user.get("username", ""))

func _on_auth_failed(operation: String, error: String) -> void:
	var prev_state = current_auth_state
	current_auth_state = AuthState.GUEST
	
	auth_state_changed.emit(prev_state, current_auth_state)
	
	if operation == "login":
		login_failed.emit(error)
	elif operation == "register":
		registration_failed.emit(error)
	
	print("[AuthManager] ", operation, " 失败: ", error)

# ============ 离线本地账号（无后端可用） ============

func _hash_password(p: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(p.to_utf8_buffer())
	return ctx.finish().hex_encode()

func _load_accounts() -> Dictionary:
	if not FileAccess.file_exists(ACCOUNTS_PATH):
		return {}
	var f = FileAccess.open(ACCOUNTS_PATH, FileAccess.READ)
	if not f:
		return {}
	var text = f.get_as_text()
	f.close()
	var json = JSON.parse_string(text)
	return json if json is Dictionary else {}

func _save_accounts(d: Dictionary) -> void:
	var f = FileAccess.open(ACCOUNTS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "\t"))
		f.close()

# ============ 登录会话持久化（防止重载后退化为游客 → 串档/账号「消失」） ============

## 记住当前登录账号的邮箱，便于下次启动自动恢复（无需重新输入密码）
func _save_session() -> void:
	var email = user_data.get("email", "")
	if email.is_empty():
		return
	var f = FileAccess.open(SESSION_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({
			"email": email,
			"token": session_token,
			"refresh_token": session_refresh_token,
			"mode": "online" if APIManager.is_online else "local"
		}))
		f.close()

## 主动退出登录时清除记住的会话
func _clear_session() -> void:
	var d = DirAccess.open("user://")
	if d:
		d.remove("session.json")

## 启动时自动恢复上次登录的本地账号；账号不存在/无记录则保持游客
func _restore_session() -> void:
	if not FileAccess.file_exists(SESSION_PATH):
		return
	var f = FileAccess.open(SESSION_PATH, FileAccess.READ)
	if not f:
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if not data is Dictionary:
		return
	var email = data.get("email", "")
	if email.is_empty() and data.get("token", "") == "":
		return
	var tok: String = data.get("token", "")
	session_refresh_token = ""
	# 哨兵值守卫：离线本地登录曾把字面量 "local" 写进 token 字段，它不可能是服务端签发的
	# 令牌 —— 带上去只会让所有接口 401（见 APIManager._note_auth_failure 的说明），
	# 因此只按"离线本地账号"恢复，绝不写入 APIManager.auth_token。
	if tok != "" and tok != "local":
		user_data = {"email": email, "username": data.get("username", email)}
		current_auth_state = AuthState.LOGGED_IN
		session_token = tok
		# 旧 session.json 没有 refresh_token 字段 → 空串，按「不可刷新」处理（不报错）
		session_refresh_token = str(data.get("refresh_token", ""))
		APIManager.set_auth_session(tok, session_refresh_token)
		if GameManager:
			GameManager.is_guest = false
		# 先标为「待校验」：联网后由 _verify_restored_session() 向 /api/auth/me 确认
		# 该令牌仍被接受，再决定是否维持登录态。
		_session_pending_verify = true
		print("[AuthManager] 已恢复本地记录的在线会话（待服务端校验）: ", email)
		return
	var accounts = _load_accounts()
	for k in accounts:
		if accounts[k].get("email", "") == email:
			user_data = accounts[k].duplicate()
			current_auth_state = AuthState.LOGGED_IN
			if GameManager:
				GameManager.is_guest = false
			print("[AuthManager] 已自动恢复登录会话: ", user_data.get("username", ""))
			return

## 注册本地账号：校验用户名/邮箱唯一性，密码哈希存储
func _register_local(username: String, email: String, password: String, phone: String) -> Dictionary:
	var accounts = _load_accounts()
	for k in accounts:
		var a = accounts[k]
		if a.get("username", "") == username:
			return {"error": true, "message": "用户名已被占用"}
		if a.get("email", "") == email:
			return {"error": true, "message": "邮箱已被注册"}
	var id = "local_" + str(Time.get_unix_time_from_system()) + "_" + str(randi())
	accounts[id] = {
		"id": id,
		"username": username,
		"email": email,
		"phone": phone,
		"password_hash": _hash_password(password),
		"created_at": Time.get_datetime_string_from_system(),
	}
	_save_accounts(accounts)
	return {"error": false, "id": id}

## 本地登录：按邮箱 + 密码哈希校验
func _login_local(email: String, password: String) -> Dictionary:
	var accounts = _load_accounts()
	var want = _hash_password(password)
	for k in accounts:
		var a = accounts[k]
		if a.get("email", "") == email and a.get("password_hash", "") == want:
			return {"error": false, "user": {"id": a.get("id"), "username": a.get("username"), "email": a.get("email")}}
	return {"error": true, "message": "邮箱或密码错误"}

# ============ 退出登录 ============

func logout() -> void:
	var prev_state = current_auth_state
	current_auth_state = AuthState.GUEST
	user_data.clear()
	session_token = ""
	session_refresh_token = ""
	_clear_session()  # 主动退出登录：清除记住的会话（但 accounts.json 中的账号本身绝不删除）
	if GameManager:
		GameManager.is_guest = true
		GameManager.clear_save()   # 主动登出：连同内存态进度一起清空，换号不串档
	
	if APIManager:
		APIManager.clear_auth()
	
	auth_state_changed.emit(prev_state, current_auth_state)
	SystemEventBus.emit_signal("user_logged_out")
	
	print("[AuthManager] 已退出登录")

# ============ 游客会话 ============

## 手动创建游客会话
func create_guest() -> void:
	if APIManager and APIManager.is_online:
		var result = await APIManager.create_guest_session()
		if not result.get("error", true):
			var data = result.get("data", {})
			guest_session_created.emit(data.get("guest_id", ""))
			print("[AuthManager] 游客会话创建成功")
