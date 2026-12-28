extends SceneTree
## 正式部署形态冒烟：客户端全部经 proxy_server.py 走 /api/*（与线上同一条链路），
## 验证「存档 → 模拟刷新 → 云端读回」在部署目录 web_build 下可用。
## 前置：隔离后端（3100 + /tmp 库）+ 部署形态代理（5061 → web_build）已启动。
##   PORT=3100 SQLITE_PATH=/tmp/deploy_verify.db STORAGE_MODE=local node backend/src/server.js
##   BACKEND_URL=http://127.0.0.1:3100 python3 proxy_server.py --port 5061 --directory godot_project/web_build

const PROXY_BASE_DEFAULT := "http://127.0.0.1:5061"
const CASE_ID := "case_deploy_web_build"

var api
var sm
var fail := 0
var passed := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(cond: bool, name: String) -> void:
	if cond:
		passed += 1
		print("[DEPLOY] PASS ", name)
	else:
		fail += 1
		print("[DEPLOY] FAIL ", name)

func _run() -> void:
	api = root.get_node_or_null("APIManager")
	sm = root.get_node_or_null("SaveManager")
	var gm = root.get_node_or_null("GameManager")
	if api == null or sm == null:
		print("[DEPLOY] FATAL autoload 缺失")
		quit(1)
		return

	# 代理地址可用 DEPLOY_PROXY_BASE 覆盖，避免端口占用冲突
	var proxy_base: String = OS.get_environment("DEPLOY_PROXY_BASE")
	if proxy_base == "":
		proxy_base = PROXY_BASE_DEFAULT
	# 防呆：本探针只允许打隔离后端（默认 5061 代理），拒绝直接指向真实后端/预览端口
	if proxy_base.ends_with(":3000") or proxy_base.ends_with(":5000") or proxy_base.contains("coze.site"):
		print("[DEPLOY] FATAL 防呆：拒绝指向真实后端 ", proxy_base, "（请用隔离后端 3100 + 代理 5061）")
		quit(1)
		return
	api.base_url = proxy_base
	api.is_online = false
	api.auth_token = ""
	# 登录态前提：游客门禁上线后 AuthManager 默认 GUEST 会把存档拦成 blocked。
	# 隔离后端是 local 模式，X-Guest-ID 即可归属空间，故用固定探针 guest id 当身份。
	var auth = root.get_node_or_null("AuthManager")
	if auth:
		auth.current_auth_state = auth.AuthState.LOGGED_IN
		auth.user_data = {"id": "probe_deploy_user", "username": "probe_deploy"}
	api.guest_id = "probe-deploy-guest"
	sm.clear_slot_local(0)
	api.pending_requests.clear()
	api._save_pending_queue()

	var online: bool = await api.probe_now()
	_check(online, "经部署代理访问 /api/health 成功（代理与后端连通）")

	gm.current_case_id = CASE_ID
	gm.current_scene_id = "scene1"
	var res: Dictionary = await sm.save_game()
	_check(str(res.get("status", "")) == "synced", "存档经代理同步成功（status=%s msg=%s）" % [str(res.get("status", "")), str(res.get("message", ""))])
	_check(bool(res.get("synced", false)), "返回 synced=true")
	_check(api.get_pending_count() == 0, "同步成功不留待传队列（队列 %d）" % api.get_pending_count())

	sm.clear_slot_local(0)
	_check(not bool(sm.get_slot_meta(0).get("exists", true)), "本地槽位已清空（模拟新浏览器/刷新）")
	var loaded: bool = await sm.load_slot(0)
	_check(loaded, "刷新后从云端读回存档")
	_check(str(gm.current_case_id) == CASE_ID, "读回的存档属于本次案件（case_id=%s）" % str(gm.current_case_id))

	sm.clear_slot_local(0)
	api.pending_requests.clear()
	api._save_pending_queue()
	# 收尾：删掉探针写入的云端存档 + 清身份，不留残留
	if api.has_identity():
		await api.delete_save_slot(0)
	api.auth_token = ""
	api.guest_id = ""
	api.is_online = false
	api.base_url = "http://127.0.0.1:1"
	print("[DEPLOY] PASS=%d FAIL=%d" % [passed, fail])
	print("[DEPLOY] DEPLOY_WEB_BUILD_%s" % ("OK" if fail == 0 else "FAILED"))
	quit(0 if fail == 0 else 1)
