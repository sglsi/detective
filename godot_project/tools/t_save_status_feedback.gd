extends SceneTree

## 回归：保存结果必须对玩家「可见且真实」——
## 原先 error 布尔无法区分「云端同步成功 / 只存本机 / 离线入队 / 写盘失败」，
## UI 各处又无条件提示「已保存」，导致玩家以为存上了、实际只在本地甚至只在内存。
##
## 覆盖：四种状态的返回字段 + 提示文案、save_sync_failed 全局横幅、30s 节流、
##       空案件拦截文案。
##
## 用法（需先起一个隔离后端供「同步成功」用例，避免污染正式库）：
##   SQLITE_PATH=/tmp/probe_save.db STORAGE_MODE=local PORT=3100 node src/server.js &
##   godot --headless --script res://tools/t_save_status_feedback.gd

const PROBE_BACKEND := "http://127.0.0.1:3100"
const PROBE_GUEST := "probe-save-status-001"

var failures: Array = []
var sm
var gm
var api
var ui
var ns

func _check(ok: bool, name: String, detail: String = "") -> void:
	if ok:
		print("[PASS] ", name, (" " + detail) if detail else "")
	else:
		failures.append(name + (" " + detail if detail else ""))
		print("[FAIL] ", name, " ", detail)

func _label_text() -> String:
	if ns and ns.get("_label") and is_instance_valid(ns._label):
		return str(ns._label.text)
	return ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame

	sm = root.get_node_or_null("SaveManager")
	gm = root.get_node_or_null("GameManager")
	api = root.get_node_or_null("APIManager")
	ui = root.get_node_or_null("UIManager")
	ns = root.get_node_or_null("NotificationSystem")
	for pair in [["SaveManager", sm], ["GameManager", gm], ["APIManager", api], ["UIManager", ui], ["NotificationSystem", ns]]:
		if pair[1] == null:
			print("[FATAL] ", pair[0], " 不可用")
			quit(1)
			return

	# 基线：进入案件（case_id 非空），登录态标记（游客 ID 亦可用于云端归属）
	gm.current_case_id = "case_blood_letter"
	gm.current_scene_id = "scene1"
	gm.is_guest = false
	api.guest_id = PROBE_GUEST
	api.auth_token = ""
	# 身份前提：登录态。AuthManager 默认 GUEST，游客门禁会把所有存档拦成 blocked
	var auth = root.get_node_or_null("AuthManager")
	if auth:
		auth.current_auth_state = auth.AuthState.LOGGED_IN
		auth.user_data = {"id": "probe_save_status_user", "username": "probe_save_status"}

	# 探针绝不碰真实后端：先把 base_url 指向不可达地址（否则 save_to_slot 里的
	# probe_now() 会探到开发后端 3000 并把存档写进真实库）
	var old_base: String = api.base_url
	api.base_url = "http://127.0.0.1:1"

	# ---------- 1) 离线入队 ----------
	api.is_online = false
	var queued: Dictionary = await sm.save_to_slot(0)
	_check(str(queued.get("status", "")) == "queued", "离线保存 status=queued", str(queued.get("status", "")))
	_check(queued.get("queued", false) == true and queued.get("synced", false) == false,
		"离线保存 queued=true / synced=false", str(queued))
	_check(queued.get("error", true) == false, "离线保存 error=false（本地已写入）")
	_check(queued.get("local_saved", false) == true, "离线保存 local_saved=true")
	_check(str(queued.get("text", "")) == "已保存到本机，联网后自动同步", "离线文案", str(queued.get("text", "")))
	sm.notify_result(queued)
	await process_frame
	_check(_label_text() == "已保存到本机，联网后自动同步", "离线提示文案正确", _label_text())

	# ---------- 2) 云端失败（连接被拒，快速失败） ----------
	api.is_online = true
	api.auth_token = "probe-fake-token"
	ns.sync_fail_toasts = 0
	ns._last_sync_fail_toast_ms = 0
	var cloud_failed: Dictionary = await sm.save_to_slot(0)
	_check(str(cloud_failed.get("status", "")) == "cloud_failed", "云端失败 status=cloud_failed", str(cloud_failed.get("status", "")))
	_check(cloud_failed.get("synced", true) == false and cloud_failed.get("queued", true) == false,
		"云端失败 synced=false / queued=false", str(cloud_failed))
	_check(cloud_failed.get("error", true) == false, "云端失败 error=false（本地仍成功）")
	_check(str(cloud_failed.get("text", "")) == "已保存到本机，云端同步失败", "云端失败文案", str(cloud_failed.get("text", "")))
	_check(int(ns.sync_fail_toasts) == 1, "save_sync_failed 触发全局横幅", str(ns.sync_fail_toasts))
	_check(_label_text().find("云端同步失败，进度已保存在本机") >= 0, "全局横幅文案正确", _label_text())
	sm.notify_result(cloud_failed)
	await process_frame
	_check(_label_text() == "已保存到本机，云端同步失败", "云端失败提示文案正确", _label_text())

	# ---------- 3) 同步成功（隔离后端；用游客身份归属，避免带上假令牌） ----------
	api.base_url = PROBE_BACKEND
	api.auth_token = ""
	var synced: Dictionary = await sm.save_to_slot(0)
	_check(str(synced.get("status", "")) == "synced", "在线保存 status=synced", str(synced.get("status", "")) + " " + str(synced.get("message", "")))
	_check(synced.get("synced", false) == true and synced.get("queued", true) == false,
		"在线保存 synced=true / queued=false", str(synced))
	_check(synced.get("error", true) == false, "在线保存 error=false")
	_check(str(synced.get("text", "")) == "已保存并同步", "同步成功文案", str(synced.get("text", "")))
	sm.notify_result(synced)
	await process_frame
	_check(_label_text() == "已保存并同步", "同步成功提示文案正确", _label_text())

	# ---------- 4) 本地写盘失败 ----------
	var path: String = sm.slot_path(0)
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.remove_absolute(abs_path)
	DirAccess.make_dir_recursive_absolute(abs_path)   # 让同名文件无法被创建
	var local_failed: Dictionary = await sm.save_to_slot(0)
	_check(str(local_failed.get("status", "")) == "local_failed", "写盘失败 status=local_failed", str(local_failed.get("status", "")))
	_check(local_failed.get("error", false) == true, "写盘失败 error=true")
	_check(local_failed.get("local_saved", true) == false, "写盘失败 local_saved=false")
	_check(str(local_failed.get("text", "")) == "保存失败，请重试", "写盘失败文案", str(local_failed.get("text", "")))
	sm.notify_result(local_failed)
	await process_frame
	_check(_label_text() == "保存失败，请重试", "写盘失败提示文案正确", _label_text())
	DirAccess.remove_absolute(abs_path)

	# ---------- 5) 节流：连续三次同步失败只提示一次 ----------
	ns.sync_fail_toasts = 0
	ns._last_sync_fail_toast_ms = 0
	for i in range(3):
		sm.save_sync_failed.emit("probe fail " + str(i))
		await process_frame
	_check(int(ns.sync_fail_toasts) == 1, "重复失败 3 次只提示 1 次（30s 节流）", str(ns.sync_fail_toasts))

	# ---------- 6) 空案件拦截文案（blocked） ----------
	gm.current_case_id = ""
	var blocked: Dictionary = await sm.save_to_slot(0)
	_check(str(blocked.get("status", "")) == "blocked", "空案件 status=blocked", str(blocked.get("status", "")))
	_check(blocked.get("error", false) == true, "空案件 error=true")
	_check(str(blocked.get("text", "")) == "尚未进入案件，没有可保存的进度", "空案件文案", str(blocked.get("text", "")))

	# ---------- 收尾：还原现场 ----------
	gm.current_case_id = "case_blood_letter"
	api.base_url = old_base
	api.is_online = false
	api.auth_token = ""
	api.guest_id = ""
	sm.clear_slot_local(0)

	print("")
	if failures.is_empty():
		print("SAVE_STATUS_FEEDBACK_OK — 保存结果可见性（四态 + 全局横幅 + 节流）全部通过")
		quit(0)
	else:
		print("SAVE_STATUS_FEEDBACK_FAIL — ", failures.size(), " 项失败: ", failures)
		quit(1)
