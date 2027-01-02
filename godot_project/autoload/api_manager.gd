extends Node

## APIManager — 前端网络层
## 封装所有后端 RESTful API 调用，统一管理：
##   - HTTP 请求发送与响应解析
##   - 认证 token 自动附加
##   - 离线降级与请求队列
##   - 超时与重试策略
##   - 错误统一处理与事件通知
##
## 通信协议见 communication_protocol.md

# ============ 配置 ============

## 后端 API 基地址（生产环境从环境变量/配置文件读取）
## 实际值由 _ready() 从 APIConfig.get_base_url() 取（见 _apply_api_config），
## 不要在别处再写死地址。默认值仅在 APIConfig 缺失时兜底。
## 默认即 127.0.0.1，避免 Windows 下 localhost→IPv6 解析导致编辑器 F5 连不上后端。
var base_url: String = "http://127.0.0.1:3000"

## 请求超时时间（秒）
var request_timeout: float = 15.0

## 最大重试次数（在线单次上传失败后的有限重试次数，见 start_upload_retry）
var max_retries: int = 2

## 上传重试退避：第 n 次重试前等 RETRY_BASE_DELAY * 2^(n-1)，封顶 RETRY_MAX_DELAY。
## 间隔不能太短：保存接口限流 200 次/15min，重试风暴会把预算打光。
const RETRY_BASE_DELAY: float = 3.0
const RETRY_MAX_DELAY: float = 60.0
## 退避倍率（探针调小到 0.02，避免真等几十秒；生产恒为 1.0）
var retry_delay_scale: float = 1.0
var _upload_retry_running: bool = false
## 最近一轮重试实际执行的重试次数（诊断与回归断言用）
var retry_attempts_done: int = 0

## 是否在线（自动检测）
var is_online: bool = false

## 离线态周期重探间隔（秒）。只在 is_online == false 时探测：在线时一次也不发。
const DEFAULT_PROBE_INTERVAL: float = 30.0
var probe_interval: float = DEFAULT_PROBE_INTERVAL

## 重探失败日志节流（秒）：离线是常态，不能每次探测都打一行日志
const PROBE_FAIL_LOG_INTERVAL: int = 60
var _last_probe_fail_log: int = 0

var _probe_timer: Timer = null
var _probing: bool = false

## Web 预览环境：追加到每个请求路径之后的沙箱查询串（如 ?x-cs-sandbox-port=3000）
## 当前保持空串：Web 端一律同源相对路径，由 proxy_server.py 负责转发，
## 平台沙箱不依赖该查询串路由（来源见 APIConfig.get_web_query_suffix）。
var url_suffix: String = ""

## 离线时缓存的请求队列（同时落盘到 PENDING_QUEUE_PATH，刷新/重启不丢）
var pending_requests: Array[Dictionary] = []

## 待传队列落盘文件。原先纯内存，Web 端刷新即丢 → 离线期间的存档永远补不上。
const PENDING_QUEUE_PATH: String = "user://pending_requests.json"

## 队列上限：超出丢最旧一条（防止损坏/长期离线堆积成巨型 JSON）
const PENDING_MAX: int = 50

## 当前认证 token（JWT）
var auth_token: String = ""

## 令牌续期用的 refresh_token（由 AuthManager 在登录/注册/恢复会话/刷新成功时写入）。
## 空串 = 不可刷新（旧 session.json、离线登录、游客、SQLite 模式都属这种情况），
## 此时 401 直接走原有的降级路径，行为与续期功能上线前一致。
var refresh_token: String = ""

## 游客 ID（UUID v4）
var guest_id: String = ""

## 活跃的 HTTP 请求数（用于并发控制）
var active_requests: int = 0

## 累计真正发出的请求数（被"无身份守卫"短路的不计）。诊断与回归测试用：
## 断言"不该发请求"时，比 curl 后端口志更直接、也更可靠。
var requests_sent: int = 0

# ============ 信号 ============

signal connectivity_changed(online: bool)
signal request_completed(endpoint: String, success: bool, data: Dictionary)
signal auth_expired
## 令牌续期成功（AuthManager 监听后写回 session.json）
signal token_refreshed(token: String, refresh_token: String)
## 单飞刷新结束（并发等待者用）
signal _refresh_done(ok: bool)
signal network_error(endpoint: String, error: String)
signal queue_flushed(count: int)
## 补传/重试上传成功（slot, 服务端 updated_at, 上传 payload 的 timestamp）
signal upload_retry_succeeded(slot: int, updated_at: String, payload_timestamp: float)
## 重试次数用尽仍未成功（队列保留，等联网恢复补传）
signal upload_retry_exhausted(attempts: int, slot: int)

# ============ 生命周期 ============

func _ready() -> void:
	_apply_api_config()
	_check_connectivity()
	# 启动即备好稳定游客身份：任何请求（含存档同步）都要带上它，
	# 否则服务端无从判断这份存档属于谁（换 id = 换存档空间）。
	ensure_guest_identity()
	# 先把上次会话没补传成功的请求捞回来（落盘队列），再开周期重探。
	load_pending_queue()
	_start_probe_timer()

## 从 APIConfig 取基地址（editor/debug → DEV、release → PROD、Web → 页面 origin）。
## Web 端这里拿到的虽是绝对 origin，但 _base() 在 Web 下恒返回 ""，
## 所有请求仍是同源相对路径，不会变成跨域绝对地址。
func _apply_api_config() -> void:
	var cfg: Node = get_node_or_null("/root/APIConfig")
	if cfg == null or not cfg.has_method("get_base_url"):
		push_warning("[APIManager] APIConfig 不可用，沿用内置默认地址 %s" % base_url)
		return
	var configured: String = str(cfg.get_base_url())
	if configured != "":
		base_url = configured

## 周期重探：只在离线态发起，每 probe_interval 秒一次。
## 在线态一次都不探测（正常请求本身就能反映连通性，无需额外流量）。
func _start_probe_timer() -> void:
	if _probe_timer != null:
		return
	_probe_timer = Timer.new()
	_probe_timer.name = "ConnectivityProbeTimer"
	_probe_timer.wait_time = probe_interval
	_probe_timer.one_shot = false
	_probe_timer.autostart = true
	add_child(_probe_timer)
	_probe_timer.timeout.connect(_on_probe_tick)

func set_probe_interval(seconds: float) -> void:
	probe_interval = maxf(seconds, 0.5)
	if _probe_timer != null:
		# start() 而不是只改 wait_time：运行中的 Timer 改等待时间不一定立刻生效
		_probe_timer.start(probe_interval)

func _on_probe_tick() -> void:
	if is_online:
		return
	if _probing:
		return
	var ok: bool = await probe_now()
	if not ok:
		_log_probe_failure()

## 重探失败日志节流：离线是常态，60 秒内只打一次，避免刷屏淹没有用日志
func _log_probe_failure() -> void:
	var now := int(Time.get_unix_time_from_system())
	if now - _last_probe_fail_log < PROBE_FAIL_LOG_INTERVAL:
		return
	_last_probe_fail_log = now
	print("[APIManager] 连通性重探失败，仍处离线（待传队列 ", pending_requests.size(), " 条）")

## 立即探测一次连通性并返回探测后的状态。
## 存档等写操作在离线态下先调用它：后端可能已经恢复，而 is_online 还停在上一次探测的结果上。
func probe_now() -> bool:
	if _probing:
		return is_online
	_probing = true
	if OS.has_feature("web"):
		var res = await _web_request(
			HTTPClient.METHOD_GET,
			_base() + "/api/health" + url_suffix,
			PackedStringArray(["Accept: application/json"]),
			""
		)
		var code = res.get("status", res.get("code", 0))
		_set_online_status(int(code) == 200, null)
	else:
		var http := HTTPRequest.new()
		add_child(http)
		http.timeout = 3.0
		var err := http.request(base_url + "/api/health" + url_suffix)
		if err != OK:
			_set_online_status(false, http)
		else:
			var r = await http.request_completed
			_set_online_status(int(r[1]) == 200, http)
	_probing = false
	return is_online

## 计算本次请求实际使用的基地址。
## Web 导出下：统一走同源相对地址 ""（由 serve_web.py / proxy_server.py
## 把 /api/* 反代到后端），彻底规避浏览器跨域 fetch 失败。
## url_suffix 追加到路径之后，沙箱环境依赖它做端口路由；同源路径 + url_suffix
## 在沙箱和本地均正确工作。
## 非 Web（编辑器/桌面）始终使用配置的绝对地址。
func _base() -> String:
	if OS.has_feature("web"):
		return ""
	return base_url

func _check_connectivity(retry: int = 1) -> void:
	## Web 导出下：同源优先走 HTTPRequest（可靠），跨域才降级 _web_fetch
	if OS.has_feature("web"):
		var res = await _web_request(
			HTTPClient.METHOD_GET,
			_base() + "/api/health" + url_suffix,
			PackedStringArray(["Accept: application/json"]),
			""
		)
		var code = res.get("status", res.get("code", 0))
		_set_online_status(code == 200, null)
		return

	## 尝试连接后端 health 端点（桌面/编辑器端，已用 127.0.0.1 规避 IPv6 解析失败）
	var http = HTTPRequest.new()
	add_child(http)
	http.use_threads = true
	http.request_completed.connect(_on_health_check.bind(http))
	
	var error = http.request(base_url + "/api/health" + url_suffix)
	if error != OK:
		_set_online_status(false, http)
		return
	
	# 超时探测：5s 内无回调（如后端刚启动）则再探测一次，仍失败才判离线。
	# 用 WeakRef 捕获 http（非直接捕获对象），避免 http 被释放后定时器触发时以「已释放捕获对象」调用 lambda 而报错。
	var t = get_tree().create_timer(5.0)
	var _http_ref = weakref(http)
	t.timeout.connect(func(): _on_health_timeout(_http_ref.get_ref(), retry))

func _on_health_check(result: int, code: int, headers: PackedStringArray, body: PackedByteArray, http: HTTPRequest) -> void:
	http.set_meta("checked", true)
	if code == 200:
		_set_online_status(true, http)
	else:
		_set_online_status(false, http)

func _on_health_timeout(http: HTTPRequest, retry: int) -> void:
	# 由定时器 bind 传入；即便 http 已被释放也仅是参数失效，方法内判活即可，不会抛捕获错误
	if not is_instance_valid(http):
		return
	if not http.get_meta("checked", false):
		if retry > 0:
			_check_connectivity(retry - 1)
		else:
			_set_online_status(false, http)

func _set_online_status(online: bool, http: HTTPRequest) -> void:
	var was_online = is_online
	is_online = online
	
	if is_instance_valid(http):
		http.queue_free()
	
	if online and not was_online:
		print("[APIManager] 网络已连接")
		connectivity_changed.emit(true)
		flush_pending()
	elif not online and was_online:
		print("[APIManager] 网络已断开，进入离线模式")
		connectivity_changed.emit(false)

# ============ HTTP 请求核心 ============

## 通用 GET 请求
func get_request(endpoint: String, auth: bool = true) -> Dictionary:
	return await _perform_request(HTTPClient.METHOD_GET, endpoint, {}, auth)

## 通用 POST 请求
func post_request(endpoint: String, body: Dictionary, auth: bool = true) -> Dictionary:
	return await _perform_request(HTTPClient.METHOD_POST, endpoint, body, auth)

## 通用 PUT 请求
func put_request(endpoint: String, body: Dictionary, auth: bool = true) -> Dictionary:
	return await _perform_request(HTTPClient.METHOD_PUT, endpoint, body, auth)

## 通用 DELETE 请求
func delete_request(endpoint: String, auth: bool = true) -> Dictionary:
	return await _perform_request(HTTPClient.METHOD_DELETE, endpoint, {}, auth)

# ============ 统一请求入口（Web / 非 Web 分流） ============

## 执行一次 HTTP 请求。
## Web 环境下改用 JavaScriptBridge.fetch（见 _web_fetch），避免 Godot HTTPRequest
## 在浏览器中对 POST/带 body 请求回调丢失（表现为注册/登录永久超时、报错）。
func _perform_request(method: int, endpoint: String, body_dict: Dictionary, auth: bool) -> Dictionary:
	# 🔴 结构性守卫：需要鉴权的请求必须先有身份（令牌或游客 ID）。
	# 两者皆空时若照常发出，请求里既无 Authorization 也无 X-Guest-ID，
	# 后端只会回 401「未提供认证令牌」——功能没有变好，只多一条控制台红字。
	# 这里直接短路，由调用方决定是入队还是降级。
	if auth and not _has_identity():
		_request_guest_identity_once()
		return {"error": true, "message": "尚无可用身份（无令牌且无游客 ID），已跳过请求"}

	var res = await _send_once(method, endpoint, body_dict, auth)
	if int(res.get("code", 0)) != 401 or auth_token == "":
		return res
	# 401：先尝试用 refresh_token 续期，成功则用新令牌把原请求重试一次（只一次）。
	if await refresh_auth_token():
		var retry_res = await _send_once(method, endpoint, body_dict, auth)
		if int(retry_res.get("code", 0)) != 401:
			return retry_res
		return _note_auth_failure(retry_res)
	return _note_auth_failure(res)

## 真正发出一次请求（不含 401 续期/重试逻辑，保证重试路径不会递归回 401 分支）
func _send_once(method: int, endpoint: String, body_dict: Dictionary, auth: bool) -> Dictionary:
	var url = _base() + endpoint + url_suffix
	var headers = _build_headers(auth)
	if not body_dict.is_empty():
		headers.append("Content-Type: application/json")
	var body_str := ""
	if not body_dict.is_empty():
		body_str = JSON.stringify(body_dict)

	requests_sent += 1     # 诊断/测试用：真正发出的请求数（被短路的不计）

	if OS.has_feature("web"):
		# 同源（本机 localhost 经 serve_web.py 代理）下 HTTPRequest 可靠且无 CORS 问题；
		# 跨域（沙箱预览）下 HTTPRequest 受 CORS 限制会失败/回调丢失，_web_request 内部
		# 会自动降级到 _web_fetch（浏览器原生 fetch + 沙箱查询串路由）。
		return await _web_request(method, url, headers, body_str)

	var http = HTTPRequest.new()
	add_child(http)
	http.use_threads = true
	var err = http.request(url, headers, method, body_str)
	if err != OK:
		http.queue_free()
		return {"error": true, "message": "请求发送失败: " + str(err)}
	return await _wait_for_response(http)

## 是否具备续期能力（持有 refresh_token）
func has_refresh_token() -> bool:
	return refresh_token != ""

## 登录/注册/恢复会话写入会话令牌时统一走这里：同时解除「坏令牌已上报」去重，
## 否则服务端再次发下同一枚令牌值时 401 会被去重吞掉（不清令牌也不广播失效）。
func set_auth_session(token: String, new_refresh_token: String = "") -> void:
	auth_token = token
	refresh_token = new_refresh_token
	_reported_bad_token = ""

## 单飞续期：同一时刻只发出一次 POST /api/auth/refresh，并发到达的 401 共用这一次的结果。
## 返回 true = 已拿到新的可用令牌（auth_token 已更新）；false = 不可刷新或刷新失败。
func refresh_auth_token() -> bool:
	if refresh_token == "":
		return false
	if _refresh_in_flight:
		var waited_ok = await _refresh_done
		return bool(waited_ok) and auth_token != ""
	_refresh_in_flight = true
	var ok := await _request_refresh()
	_refresh_in_flight = false
	_refresh_done.emit(ok)
	return ok and auth_token != ""

## 发出续期请求并更新内存令牌（只在 refresh_auth_token 的单飞临界区内调用）
func _request_refresh() -> bool:
	var rt := refresh_token
	if rt == "":
		return false
	# 注意：走 _send_once（不走 _perform_request），续期请求自身的 401 不会再次触发续期
	var res = await _send_once(HTTPClient.METHOD_POST, "/api/auth/refresh", {"refresh_token": rt}, false)
	if res.get("error", false):
		# 401（refresh_token 被拒）/ 501（当前存储模式不支持续期）/ 网络错误 → 统一降级重新登录
		print("[APIManager] 令牌续期失败 (code=", int(res.get("code", 0)), ")，走重新登录")
		return false
	var data = res.get("data", {})
	var new_token := str(data.get("token", ""))
	if new_token == "":
		print("[APIManager] 令牌续期响应缺少 token，走重新登录")
		return false
	auth_token = new_token
	var new_rt := str(data.get("refresh_token", ""))
	if new_rt != "":
		refresh_token = new_rt
	_reported_bad_token = ""
	token_refreshed.emit(auth_token, refresh_token)
	print("[APIManager] 令牌续期成功")
	return true

## 令牌失效自愈（所有请求的统一出口）
##
## 背景：后端要求「带 Authorization 头」时就**不再走游客回退**（见 middleware/auth.js）——
## 即 `X-Guest-ID` 的兜底只在没有 Authorization 头时生效。因此一旦本地残留一枚
## 服务端不认的令牌（过期、后端换过 JWT_SECRET、或离线登录写下的哨兵值），
## 客户端就会带着它请求所有接口 → 全站 401，且自己不会恢复。
##
## 处理：识别到 401 且本地确实持有令牌 → 丢弃它并广播 auth_expired，让 AuthManager
## 清会话、降级游客、重试。按「令牌值」去重，同一枚坏令牌只广播一次（避免刷屏），
## 换新令牌后自动重新武装。
var _reported_bad_token: String = ""

## 单飞续期锁：true 时其他 401 等待本次续期结果，不再另发 refresh 请求
var _refresh_in_flight: bool = false

func _note_auth_failure(res: Dictionary) -> Dictionary:
	if int(res.get("code", 0)) != 401:
		return res
	if auth_token == "":
		return res          # 本就是游客/未登录：401 只是说明该接口需要登录，属正常
	if _reported_bad_token == auth_token:
		return res          # 同一枚坏令牌已上报过
	_reported_bad_token = auth_token
	auth_token = ""
	print("[APIManager] 本地令牌已被服务端拒绝（401），已清除并向 AuthManager 广播失效")
	auth_expired.emit()
	return res

## 是否持有可用于鉴权的令牌（区别于"游客模式"）
func has_auth_token() -> bool:
	return auth_token != ""

## 是否已有任一可用身份（令牌 或 游客 ID）。后端 authRequired 二者认其一：
## 有 Authorization 头走令牌；只有 X-Guest-ID 时按游客放行；两者皆无则 401。
func _has_identity() -> bool:
	return auth_token != "" or guest_id != ""

## 公开版身份判定（存档同步等外部调用需要）
func has_identity() -> bool:
	return _has_identity()

## 稳定游客身份（存档的归属键）
##
## 云端存档以 X-Guest-ID 为归属键：若每次启动都换一个新 id，玩家在服务端
## 的存档就永远取不回来（换 id = 换存档空间）。因此这里给出**稳定 id**：
##   1) 本地持久化（user://；Web 端为 IndexedDB，同一 origin 内稳定）
##   2) 设备派生 id（浏览器特征哈希）—— 本地存储随环境重建失效时的兜底，
##      同一浏览器仍能算出同一个 id，存档得以找回
const GUEST_ID_PATH := "user://guest_identity.json"
var _stable_guest_id: String = ""

func ensure_guest_identity() -> String:
	if _stable_guest_id != "":
		guest_id = _stable_guest_id
		return _stable_guest_id

	if FileAccess.file_exists(GUEST_ID_PATH):
		var f = FileAccess.open(GUEST_ID_PATH, FileAccess.READ)
		if f:
			var stored := f.get_as_text().strip_edges()
			f.close()
			if stored != "":
				_stable_guest_id = stored
				guest_id = stored
				return stored

	var derived := _derive_device_guest_id()
	var wf = FileAccess.open(GUEST_ID_PATH, FileAccess.WRITE)
	if wf:
		wf.store_string(derived)
		wf.close()
	_stable_guest_id = derived
	guest_id = derived
	print("[APIManager] 游客身份就绪: ", derived.substr(0, 12), "…")
	return derived

## 设备派生 id：同一台设备/同一浏览器恒定，环境重建后仍能对上同一份云端存档。
## 只取不会随环境抖动的量：UA 版本号与屏幕尺寸都会变（浏览器升级/改窗口大小），
## 一旦纳入指纹，玩家就会"莫名其妙丢失存档"——这比丢指纹更糟。
func _derive_device_guest_id() -> String:
	var parts := PackedStringArray()
	parts.append("victoria-london-detective")
	parts.append(OS.get_name())
	parts.append(OS.get_locale())
	if OS.has_feature("web"):
		parts.append(str(JavaScriptBridge.eval(
			"""(function(){
				try {
					var ua = navigator.userAgent || '';
					var family = /Firefox\\//.test(ua) ? 'firefox'
						: /Edg\\//.test(ua) ? 'edge'
						: /Chrome\\//.test(ua) ? 'chrome'
						: /Safari\\//.test(ua) ? 'safari' : 'other';
					return [navigator.platform || '', navigator.language || '',
						navigator.hardwareConcurrency || 0, screen.colorDepth || 0,
						family, Intl.DateTimeFormat().resolvedOptions().timeZone || ''].join('|');
				} catch(e) { return ''; }
			})()""", true)))
	else:
		parts.append(OS.get_model_name())
		parts.append(str(OS.get_unique_id()))
	var digest := ("\n".join(parts)).sha256_text()
	return "dev_" + digest.substr(0, 32)

## 无身份时发起一次"补建游客会话"（每代只尝试一次，避免请求风暴/递归）。
## 游客会话创建走 auth=false，不会再次进入本守卫。
var _guest_requested := false

func _request_guest_identity_once() -> void:
	if _guest_requested or not is_online:
		return
	_guest_requested = true
	if AuthManager and AuthManager.has_method("_init_guest_session"):
		AuthManager._init_guest_session.call_deferred()
	else:
		create_guest_session.call_deferred()

## 等待 HTTP 响应（含超时处理）
## 直接 await http.request_completed 信号（Godot 标准写法），避免用「while + 捕获变量
## 轮询 process_frame」导致的协程陷阱：信号回调里把 completed=true 写回闭包捕获变量，
## 但恢复中的 while 循环读到的仍是旧值，最终误判超时（表现为 register/login 全部“请求超时”、
## 误以为无后端）。超时由独立定时器并发处理，二者谁先到谁生效。
func _wait_for_response(http: HTTPRequest) -> Dictionary:
	active_requests += 1

	var completed := false
	var response := {}

	# 超时定时器：与 request_completed 竞速，先到者生效。
	# 关键：lambda 通过 WeakRef 持有 http，避免 http 被释放后定时器触发时以「已释放捕获对象」调用
	# lambda 而报错（headless 下会让整个启动中止，所有 SceneTree 测试无法运行）。
	var timer = get_tree().create_timer(request_timeout)
	var http_ref = weakref(http)
	var _on_timeout = func():
		if completed:
			return
		completed = true
		response = {"error": true, "message": "请求超时"}
		var h = http_ref.get_ref()
		if h != null and is_instance_valid(h):
			h.cancel_request()
	timer.timeout.connect(_on_timeout)

	var args = await http.request_completed
	if not completed:
		completed = true
		response = _parse_response(args[0], args[1], args[3])

	# 请求已结束（成功/失败/错误）→ 断开超时定时器信号，避免其在 http 释放后触发。
	if is_instance_valid(timer):
		timer.timeout.disconnect(_on_timeout)
	http.queue_free()
	active_requests -= 1
	return response

## 构建请求头
func _build_headers(auth: bool) -> PackedStringArray:
	var headers = PackedStringArray(["Accept: application/json"])
	
	if auth and auth_token:
		headers.append("Authorization: Bearer " + auth_token)
	
	if guest_id:
		headers.append("X-Guest-ID: " + guest_id)
	
	return headers

## 解析 HTTP 响应
func _parse_response(result: int, code: int, body: PackedByteArray) -> Dictionary:
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"error": true, "message": "网络请求失败, code: " + str(result)}
	
	var body_str = body.get_string_from_utf8()
	var json = JSON.new()
	var parse_error = json.parse(body_str)
	
	if parse_error != OK:
		return {"error": true, "message": "响应解析失败", "raw": body_str}
	
	var data = json.get_data()
	if code >= 400:
		return {"error": true, "code": code, "message": data.get("error", "服务器错误")}
	
	return {"error": false, "code": code, "data": data}

# ============ Web 环境网络层（JavaScriptBridge.fetch） ============
# Godot Web 导出的 HTTPRequest 在浏览器中对 POST/带 body 请求常回调丢失，
# 这里直接用浏览器原生 fetch（经 JavaScriptBridge）发请求，并把结果写回 JS 全局对象，
# GDScript 侧以唯一 key 轮询读取。非 Web 环境不会走到此分支。

## Web 环境统一请求入口
## 注意：Godot 的 HTTPRequest 节点在 Web 导出中**不接受相对路径**，会报
## "Error parsing URL: '/api/...'" 并回调失败；且 POST/带 body 请求在部分浏览器下回调丢失。
## 因此 Web 下统一走浏览器原生 fetch（_web_fetch），它能正确处理同源相对路径，
## 跨域（沙箱预览）场景由 _web_fetch 用沙箱查询串做端口路由。
func _web_request(method: int, url: String, headers: PackedStringArray, body_str: String) -> Dictionary:
	return await _web_fetch(method, url, headers, body_str)

func _web_fetch(method: int, url: String, headers: PackedStringArray, body_str: String) -> Dictionary:
	# 局部状态，避免并发请求（游客会话 / 注册 / 登录）互相覆盖导致请求永不完成
	var _done := false
	var _resp := {}

	var method_str := "GET"
	match method:
		HTTPClient.METHOD_POST: method_str = "POST"
		HTTPClient.METHOD_PUT: method_str = "PUT"
		HTTPClient.METHOD_DELETE: method_str = "DELETE"
		HTTPClient.METHOD_PATCH: method_str = "PATCH"

	# 唯一 key，避免并发请求串扰
	var key: String = "r" + str(Time.get_ticks_usec())

	var js := """
	(function(){
		try {
			var key = __GODOT_KEY__;
			window.__godot_web_resp = window.__godot_web_resp || {};
			var method = __GODOT_METHOD__;
			var url = __GODOT_URL__;
			var headers = __GODOT_HEADERS__;
			var body = __GODOT_BODY__;
			var h = {};
			if (headers) {
				for (var i = 0; i < headers.length; i++) {
					var s = headers[i].indexOf(': ');
					if (s >= 0) { h[headers[i].substring(0, s)] = headers[i].substring(s + 2); }
				}
			}
			var init = { method: method, headers: h };
			if (body && body.length > 0 && method !== 'GET' && method !== 'HEAD') { init.body = body; }
			fetch(url, init).then(function(resp){
				return resp.text().then(function(t){ return { status: resp.status, body: t }; });
			}).then(function(r){
				window.__godot_web_resp[key] = JSON.stringify(r);
			}).catch(function(e){
				window.__godot_web_resp[key] = JSON.stringify({ status: 0, body: String(e) });
			});
		} catch (e) {
			window.__godot_web_resp[__GODOT_KEY__] = JSON.stringify({ status: 0, body: String(e) });
		}
	})();
	""".replace("__GODOT_KEY__", JSON.stringify(key)) \
	   .replace("__GODOT_METHOD__", JSON.stringify(method_str)) \
	   .replace("__GODOT_URL__", JSON.stringify(url)) \
	   .replace("__GODOT_HEADERS__", JSON.stringify(headers)) \
	   .replace("__GODOT_BODY__", JSON.stringify(body_str))

	JavaScriptBridge.eval(js, true)

	# 超时守卫
	var guard = get_tree().create_timer(request_timeout)
	var timed_out := false
	guard.timeout.connect(func():
		if not _done:
			_done = true
			_resp = {"error": true, "message": "请求超时"}
			timed_out = true
	)

	while not _done:
		await get_tree().process_frame
		var raw = JavaScriptBridge.eval(
			"window.__godot_web_resp && window.__godot_web_resp[__GODOT_KEY__] ? window.__godot_web_resp[__GODOT_KEY__] : ''".replace("__GODOT_KEY__", JSON.stringify(key)),
			true
		)
		if typeof(raw) == TYPE_STRING and raw != "":
			_done = true
			var json = JSON.new()
			if json.parse(raw) == OK:
				_resp = json.get_data()
			else:
				_resp = {"error": true, "message": "响应解析失败", "raw": raw}
			JavaScriptBridge.eval("if(window.__godot_web_resp){ delete window.__godot_web_resp[__GODOT_KEY__]; }".replace("__GODOT_KEY__", JSON.stringify(key)), true)

	# 如果 JS fetch 超时（_web_fetch 的罕见 bug），兜底走 HTTPRequest 重试
	if timed_out:
		return await _web_fetch_fallback(method, url, headers, body_str)

	return _parse_web_response(_resp)

## _web_fetch 兜底：当 JavaScriptBridge.fetch 超时时，改用 Godot HTTPRequest
## 重试（同源请求下无 CORS 问题，HTTPRequest 应能正常工作）。
func _web_fetch_fallback(method: int, url: String, headers: PackedStringArray, body_str: String) -> Dictionary:
	print("[APIManager] _web_fetch 超时，降级到 HTTPRequest: ", url)
	var http = HTTPRequest.new()
	add_child(http)
	http.use_threads = true
	var err = http.request(url, headers, method, body_str)
	if err != OK:
		http.queue_free()
		return {"error": true, "message": "请求发送失败: " + str(err)}
	# 复用桌面端的等待机制
	return await _wait_for_response(http)

func _parse_web_response(res: Dictionary) -> Dictionary:
	if res.get("error", false):
		return {"error": true, "message": res.get("message", "网络请求失败")}
	var code = res.get("status", 0)
	var body_str = res.get("body", "")
	if code == 0:
		return {"error": true, "message": "网络请求失败: " + body_str}
	var json = JSON.new()
	var perr = json.parse(body_str)
	if perr != OK:
		return {"error": true, "message": "响应解析失败", "raw": body_str}
	var data = json.get_data()
	if code >= 400:
		var msg = data.get("error", "服务器错误") if data is Dictionary else "服务器错误"
		return {"error": true, "code": code, "message": msg}
	return {"error": false, "code": code, "data": data}

# ============ 认证 API ============

## POST /api/auth/register — 用户注册
func register_user(email: String, password: String, username: String = "", phone: String = "") -> Dictionary:
	var body = {
		"email": email,
		"password": password,
		"username": username,
		"phone": phone,
	}
	
	var response = await post_request("/api/auth/register", body, false)
	request_completed.emit("register", not response.get("error", true), response)
	return response

## POST /api/auth/login — 用户登录
func login_user(email: String, password: String) -> Dictionary:
	var body = {
		"email": email,
		"password": password,
	}
	
	var response = await post_request("/api/auth/login", body, false)
	
	if not response.get("error", true) and response.has("data"):
		var data = response["data"]
		if data.has("token"):
			set_auth_session(str(data["token"]), str(data.get("refresh_token", "")))
			print("[APIManager] 登录成功, token已保存")
	
	request_completed.emit("login", not response.get("error", true), response)
	return response

## POST /api/auth/guest — 创建游客会话
func create_guest_session() -> Dictionary:
	var response = await post_request("/api/auth/guest", {}, false)

	if not response.get("error", true) and response.has("data"):
		var data = response["data"]
		if data.has("guest_id"):
			# 服务端每次都新建游客 id，直接采用会让「同一玩家」在不同会话里
			# 对应到不同存档空间（云端存档再也取不回来）。因此以本地稳定 id 为准，
			# 服务端 id 只在没有稳定 id 时作为兜底。
			if _stable_guest_id == "":
				_stable_guest_id = str(data["guest_id"])
				var wf = FileAccess.open(GUEST_ID_PATH, FileAccess.WRITE)
				if wf:
					wf.store_string(_stable_guest_id)
					wf.close()
			guest_id = _stable_guest_id
			_guest_requested = false   # 身份已就绪；日后再次丢失可再补建
			print("[APIManager] 游客会话已创建: ", guest_id)

	request_completed.emit("guest", not response.get("error", true), response)
	return response

## 清除认证状态
func clear_auth() -> void:
	auth_token = ""
	refresh_token = ""
	_reported_bad_token = ""
	_guest_requested = false   # 允许重新补建游客身份
	# 游客 id 保持不变：它是云端存档的归属键，清掉就等于丢掉自己的存档空间。
	# 但离线队列里旧账号的写入必须丢弃：登出后 guest_id 仍在（_has_identity() 为真），
	# 联网时 flush_pending / 上传重试会以游客（或换号后的新账号）身份把旧账号的存档补传
	# 进新身份空间，或替旧账号执行待补删云端墓碑。本地存档文件不动。
	_drop_all_pending_uploads()
	if SaveManager != null and SaveManager.has_method("clear_pending_cloud_deletes"):
		SaveManager.clear_pending_cloud_deletes()

## 丢弃离线队列里所有「写存档 / 写进度」项（登出换身份时用；其余请求类型不动）。
func _drop_all_pending_uploads() -> int:
	var kept: Array[Dictionary] = []
	var removed := 0
	for req in pending_requests:
		var t := str(req.get("type", ""))
		if t == "upload_save" or t == "update_progress":
			removed += 1
			continue
		kept.append(req)
	if removed > 0:
		pending_requests = kept
		_save_pending_queue()
		print("[APIManager] 登出：已丢弃离线队列里 ", removed, " 条旧账号的存档/进度写入项")
	return removed

# ============ 存档 API ============

## GET /api/saves — 获取存档列表
func get_save_list() -> Dictionary:
	var response = await get_request("/api/saves")
	return response

## GET /api/saves/latest — 获取最新存档
func get_latest_save(case_id: String = "") -> Dictionary:
	var endpoint = "/api/saves/latest"
	if case_id:
		endpoint += "?case_id=" + case_id.uri_encode()
	
	var response = await get_request(endpoint)
	return response

## GET /api/saves/slot/:slot — 获取指定槽位的完整存档
## 客户端本地缓存（Web 端 IndexedDB）随环境重建丢失时，用它把存档拉回本地。
func get_save_slot(slot: int) -> Dictionary:
	var response = await get_request("/api/saves/slot/" + str(slot))
	return response

## POST /api/saves — 上传存档（M1 策略：覆盖同案件最新存档）
func upload_save(save_data: Dictionary) -> Dictionary:
	var response = await post_request("/api/saves", save_data)
	request_completed.emit("upload_save", not response.get("error", true), response)
	return response

## DELETE /api/saves/slot/:slot — 删除云端某槽位存档（服务端按 user_id + slot 双条件删）
func delete_save_slot(slot: int) -> Dictionary:
	var response = await delete_request("/api/saves/slot/" + str(slot))
	request_completed.emit("delete_save", not response.get("error", true), response)
	return response

# ============ 案件进度 API ============

## GET /api/progress/:caseId — 获取案件进度
## 空 case_id 直接短路：否则会拼出 `/api/progress/`（后端无此路由），
## 徒增一个困惑的 4xx 且无任何意义。
func get_case_progress(case_id: String) -> Dictionary:
	var cid := case_id.strip_edges()
	if cid.is_empty():
		push_warning("[APIManager] get_case_progress 缺少 case_id，已跳过请求")
		return {"error": true, "message": "缺少 case_id"}
	var endpoint = "/api/progress/" + cid.uri_encode()
	var response = await get_request(endpoint)
	return response

## PUT /api/progress/:caseId — 更新案件进度
## 空 case_id 同上：短路，不发请求。
func update_case_progress(case_id: String, progress_data: Dictionary) -> Dictionary:
	var cid := case_id.strip_edges()
	if cid.is_empty():
		push_warning("[APIManager] update_case_progress 缺少 case_id，已跳过请求")
		return {"error": true, "message": "缺少 case_id"}
	var endpoint = "/api/progress/" + cid.uri_encode()
	var response = await put_request(endpoint, progress_data)
	request_completed.emit("update_progress", not response.get("error", true), response)
	return response

## GET /api/progress — 获取所有案件进度
func get_all_progress() -> Dictionary:
	var response = await get_request("/api/progress")
	return response

# ============ 健康检查 API ============

## GET /api/health — 服务器健康检查
func health_check() -> Dictionary:
	var response = await get_request("/api/health", false)
	return response

## GET /api/auth/me — 校验当前令牌是否仍被服务端接受，并取回身份
## 200 = 令牌有效；401 = 令牌已失效（由 _note_auth_failure 自动清令牌并广播 auth_expired）
func get_current_user() -> Dictionary:
	return await get_request("/api/auth/me")

# ============ 离线队列 ============

## 当前身份的稳定归属键（离线队列项按此归属）。取不到时返回 ""（视为无归属）。
func _current_queue_owner() -> String:
	var am = get_node_or_null("/root/AuthManager")
	if am != null and am.has_method("current_owner_key"):
		return str(am.current_owner_key())
	return ""

## 将请求加入离线队列（立即落盘）
func _queue_request(request_type: String, data: Dictionary) -> void:
	pending_requests.append({
		"type": request_type,
		"data": data,
		"timestamp": Time.get_unix_time_from_system(),
		# 归属身份：回放时若身份已变（登录过期降级游客 / 换号），该项暂停回放而不是
		# 拿游客身份把登录用户的存档写进游客空间
		"owner": _current_queue_owner(),
	})
	_normalize_queue()
	_save_pending_queue()
	print("[APIManager] 请求已加入离线队列 (", request_type, "), 队列长度: ", pending_requests.size())

## 队列规整：同一 slot 的 upload_save 只留最后一条；超出上限丢最旧一条。
func _normalize_queue() -> void:
	if pending_requests.is_empty():
		return
	var seen := {}
	var kept: Array[Dictionary] = []
	for i in range(pending_requests.size() - 1, -1, -1):
		var req: Dictionary = pending_requests[i]
		var key := _queue_dedupe_key(req)
		if key != "":
			if seen.has(key):
				print("[APIManager] 离线队列去重：丢弃被覆盖的旧请求 ", key)
				continue
			seen[key] = true
		kept.append(req)
	kept.reverse()
	pending_requests = kept
	while pending_requests.size() > PENDING_MAX:
		var dropped: Dictionary = pending_requests.pop_front()
		push_warning("[APIManager] 离线队列超过上限 %d，已丢弃最旧请求: %s"
			% [PENDING_MAX, str(dropped.get("type", "?"))])

## 去重键：同一 upload_save + 同一 slot 只保留最后一次（否则补传旧档会把新档盖回去）。
## 其他类型返回空串表示不参与去重。
func _queue_dedupe_key(req: Dictionary) -> String:
	if str(req.get("type", "")) != "upload_save":
		return ""
	var d = req.get("data", {})
	if not d is Dictionary:
		return ""
	return "upload_save:slot_" + str(int(d.get("slot", 0)))

## 队列落盘：每次入队/出队都写，Web 端刷新/重启后仍能补传
func _save_pending_queue() -> void:
	var f := FileAccess.open(PENDING_QUEUE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("[APIManager] 离线队列写盘失败: " + PENDING_QUEUE_PATH)
		return
	f.store_string(JSON.stringify(pending_requests, "\t"))
	f.close()

## 启动加载队列：文件损坏/结构异常一律 WARN 后降级为空队列，不许崩。
func load_pending_queue() -> void:
	pending_requests.clear()
	if not FileAccess.file_exists(PENDING_QUEUE_PATH):
		return
	var f := FileAccess.open(PENDING_QUEUE_PATH, FileAccess.READ)
	if f == null:
		push_warning("[APIManager] 离线队列文件无法读取，已降级为空队列")
		return
	var text := f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Array:
		push_warning("[APIManager] 离线队列文件损坏，已降级为空队列: " + PENDING_QUEUE_PATH)
		return
	var parsed = parser.data
	var skipped := 0
	for item in parsed:
		if item is Dictionary and item.has("type") and item.get("data") is Dictionary:
			pending_requests.append(item)
		else:
			skipped += 1
	_normalize_queue()
	print("[APIManager] 已恢复离线队列: ", pending_requests.size(), " 条",
		"" if skipped == 0 else "（跳过 %d 条异常记录）" % skipped)

## 失败是否值得重试：无 HTTP 状态码（网络失败 / 超时 / 响应解析失败）与 5xx、429 可重试；
## 400/401/403/404 等语义性拒绝重试没有意义（401 由 _note_auth_failure 走 auth_expired 流程，
## 若在此重试就是死循环）。
func is_retryable_error(res: Dictionary) -> bool:
	if not res.get("error", false):
		return false
	var code := int(res.get("code", 0))
	if code == 0:
		return true
	return code == 429 or code >= 500

## 清掉某槽位的待补传上传项（在线直传成功 / 重试成功 / 不可重试错误后调用）。
## 不清理的话：旧档留在队列里，下次联网 flush 会把刚存的新档盖回旧内容。
func drop_pending_upload(slot: int) -> int:
	var kept: Array[Dictionary] = []
	var removed := 0
	for req in pending_requests:
		if str(req.get("type", "")) == "upload_save":
			var d = req.get("data", {})
			if d is Dictionary and int(d.get("slot", 0)) == slot:
				removed += 1
				continue
		kept.append(req)
	if removed > 0:
		pending_requests = kept
		_save_pending_queue()
		print("[APIManager] 已清除槽位 ", slot, " 的待补传上传项: ", removed, " 条")
	return removed

## 待补传的 upload_save 槽位列表（重读队列：重试期间玩家又存了新进度，
## 队列里该项已被 _normalize_queue 去重替换成最新那份，上传的自然是新内容）
func _pending_upload_slots() -> Array:
	var slots: Array = []
	for req in pending_requests:
		if str(req.get("type", "")) != "upload_save":
			continue
		var d = req.get("data", {})
		if d is Dictionary:
			var slot := int(d.get("slot", 0))
			if not slots.has(slot):
				slots.append(slot)
	return slots

func _find_pending_upload(slot: int) -> Dictionary:
	for req in pending_requests:
		if str(req.get("type", "")) != "upload_save":
			continue
		var d = req.get("data", {})
		if d is Dictionary and int(d.get("slot", 0)) == slot:
			return req
	return {}

## 该槽位的 upload_save 是否已失效（已删档 / 本地无档）：命中必须丢弃队列项，
## 否则补传会把玩家删掉的存档传回云端，槽位复活。
func _slot_upload_invalid(slot: int) -> bool:
	if SaveManager != null and SaveManager.has_method("is_slot_upload_invalid"):
		return SaveManager.is_slot_upload_invalid(slot)
	return false

## 清掉队列里所有已失效的 upload_save 项（返回丢弃条数）。
func _drop_invalid_pending_uploads() -> int:
	var dropped := 0
	for slot in _pending_upload_slots():
		if _slot_upload_invalid(slot):
			dropped += drop_pending_upload(slot)
	return dropped

## 启动一轮有限重试（幂等：已在跑就不重开）。最多 max_retries 次，退避递增；
## 成功即出队并广播 upload_retry_succeeded；耗尽保留队列项并广播 upload_retry_exhausted。
func start_upload_retry() -> void:
	if _upload_retry_running:
		return
	_drop_invalid_pending_uploads()
	if _pending_upload_slots().is_empty():
		return
	_upload_retry_running = true
	retry_attempts_done = 0
	_run_upload_retry()

func _run_upload_retry() -> void:
	var attempts := 0
	var max_attempts := maxi(max_retries, 0)
	var last_slot := -1
	while attempts < max_attempts and not _pending_upload_slots().is_empty():
		var delay: float = minf(RETRY_BASE_DELAY * pow(2.0, float(attempts)), RETRY_MAX_DELAY)
		delay *= maxf(retry_delay_scale, 0.0)
		if delay > 0.0:
			await get_tree().create_timer(delay).timeout
		if not _has_identity():
			print("[APIManager] 上传重试中止：当前没有可用身份，待补传队列保留")
			break
		if not is_online:
			print("[APIManager] 上传重试中止：当前离线，待补传队列保留（联网恢复后由 flush_pending 补传）")
			break
		_drop_invalid_pending_uploads()
		if _pending_upload_slots().is_empty():
			break
		attempts += 1
		retry_attempts_done = attempts
		for slot in _pending_upload_slots():
			var req := _find_pending_upload(slot)
			if req.is_empty():
				continue
			last_slot = slot
			var res = await upload_save(req["data"])
			if not res.get("error", true):
				drop_pending_upload(slot)
				var data = res.get("data", {})
				upload_retry_succeeded.emit(slot, str(data.get("updated_at", "")), float(req["data"].get("timestamp", 0.0)))
				print("[APIManager] 重试上传成功 (槽位 ", slot, ")，已移出待补传队列")
				continue
			if not is_retryable_error(res):
				drop_pending_upload(slot)
				print("[APIManager] 上传返回不可重试错误 (code=", int(res.get("code", 0)),
					")，已移出待补传队列: ", str(res.get("message", "")))
				continue
			print("[APIManager] 重试上传失败 (第 ", attempts, "/", max_attempts,
				" 次, 槽位 ", slot, "): ", str(res.get("message", "")))
	_upload_retry_running = false
	if not _pending_upload_slots().is_empty():
		print("[APIManager] 上传重试已用尽 (", attempts, "/", max_attempts, ")，队列保留待联网恢复补传")
		upload_retry_exhausted.emit(attempts, last_slot)

## 刷新离线队列（网络恢复后自动调用 / 启动补传）
func flush_pending() -> void:
	if pending_requests.is_empty():
		return
	
	var flushed_count = 0
	var queue_copy: Array[Dictionary] = pending_requests.duplicate()
	pending_requests.clear()
	
	print("[APIManager] 开始刷新离线队列, 共 ", queue_copy.size(), " 条请求")
	
	for req in queue_copy:
		# 回放前守卫：既无令牌又无游客身份时，任何鉴权接口都必然 401。
		# 此时把请求留在队列里等身份就绪，避免每次重连都刷一轮 401。
		if not _has_identity():
			pending_requests.append(req)
			continue
		# 归属守卫：队列项属于别的身份（登录过期降级游客 / 换了账号）→ 暂停回放并保留，
		# 等原身份回来再补传。旧队列项无 owner 字段时按原行为放行（向后兼容）。
		var owner := str(req.get("owner", ""))
		if owner != "" and owner != _current_queue_owner():
			pending_requests.append(req)
			continue

		var success = false
		var drop_dirty = false     # true = 脏数据，丢弃且不再重入队
		match req["type"]:
			"register":
				var r = await register_user(
					req["data"].get("email", ""),
					req["data"].get("password", ""),
					req["data"].get("username", ""),
					req["data"].get("phone", "")
				)
				success = not r.get("error", true)
			"upload_save":
				var up_slot := int(req["data"].get("slot", 0))
				if _slot_upload_invalid(up_slot):
					# 槽位已被玩家删除（墓碑在身 / 本地无档）→ 丢弃而不是补传，避免删掉的存档复活
					print("[APIManager] 离线队列：槽位 ", up_slot, " 已删除，丢弃待补传上传项")
					drop_dirty = true
				else:
					var rs = await upload_save(req["data"])
					success = not rs.get("error", true)
					if success:
						# 补传成功要让 SaveManager 把槽位状态从 cloud_failed 回写为 synced 并记下服务端时间
						var rs_data = rs.get("data", {})
						upload_retry_succeeded.emit(int(req["data"].get("slot", 0)),
							str(rs_data.get("updated_at", "")), float(req["data"].get("timestamp", 0.0)))
			"update_progress":
				var cid: String = str(req["data"].get("case_id", ""))
				if cid.strip_edges().is_empty():
					# 空 caseId 拼不出有效 URL（后端也会拒），属无法修复的脏数据 → 丢弃，
					# 否则每次刷新队列都会白跑一趟并留下一条 4xx。
					print("[APIManager] 离线队列：丢弃缺少 case_id 的进度上报")
					drop_dirty = true
				else:
					# 队列里存的是 {case_id, progress}：body 必须取 progress 子项，
					# 不能把整包当 progress（旧实现传错结构，服务端存到的字段是错的）。
					var rp = await update_case_progress(cid, req["data"].get("progress", {}))
					success = not rp.get("error", true)
			_:
				print("[APIManager] 离线队列：丢弃未知类型请求 ", str(req.get("type", "")))
				drop_dirty = true

		if drop_dirty:
			_save_pending_queue()
			continue
		if success:
			flushed_count += 1
			# 成功一条立即落盘：中途关闭/崩溃不会把已补传的请求再补一遍
			_save_pending_queue()
		else:
			# 失败的留在队列里，等下次连通性恢复再试（顺序保持原样）
			pending_requests.append(req)
	
	_save_pending_queue()
	print("[APIManager] 离线队列刷新完成: ", flushed_count, "/", queue_copy.size())
	queue_flushed.emit(flushed_count)

## 获取离线队列信息
func get_pending_count() -> int:
	return pending_requests.size()

## 获取网络状态摘要
func get_status() -> Dictionary:
	return {
		"online": is_online,
		"base_url": base_url,
		"authenticated": auth_token != "",
		"guest_id": guest_id,
		"active_requests": active_requests,
		"pending_count": pending_requests.size(),
	}
