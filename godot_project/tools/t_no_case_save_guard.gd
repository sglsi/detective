extends SceneTree

## 回归：未进案件（current_case_id 为空）时存档必须被拦截——
## 否则会用空数据覆盖本地真实存档，并向后端发出必然 400 的请求。
## 用法：godot --headless --script res://tools/t_no_case_save_guard.gd

var failures: Array = []

func _check(ok: bool, name: String, detail: String = "") -> void:
	if ok:
		print("[PASS] ", name, (" " + detail) if detail else "")
	else:
		failures.append(name + (" " + detail if detail else ""))
		print("[FAIL] ", name, " ", detail)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame

	var sm = root.get_node_or_null("SaveManager")
	if sm == null:
		print("[FATAL] SaveManager 不可用")
		quit(1)
		return

	var gm = root.get_node_or_null("GameManager")
	if gm == null:
		print("[FATAL] GameManager 不可用")
		quit(1)
		return

	# 探针不碰任何真实后端：base_url 指向不可达地址，保持离线
	var api = root.get_node_or_null("APIManager")
	if api:
		api.base_url = "http://127.0.0.1:1"
		api.is_online = false
		api.guest_id = ""
		api.auth_token = ""

	# 身份前提：登录态（AuthManager 默认 GUEST，游客门禁会把存档拦成 blocked）
	var auth = root.get_node_or_null("AuthManager")
	if auth:
		auth.current_auth_state = auth.AuthState.LOGGED_IN
		auth.user_data = {"id": "probe_no_case_user", "username": "probe_no_case"}

	# 1) 先造一份合法存档（case_id 非空），作为"真实存档"基线
	gm.current_case_id = "case_blood_letter"
	gm.current_scene_id = "scene1"
	var seeded: Dictionary = await sm.save_to_slot(0)
	_check(not seeded.get("error", true), "合法案件可正常存档", str(seeded))
	var before_meta: Dictionary = sm.get_slot_meta(0)
	_check(before_meta.get("exists", false), "合法存档在列表中可见")

	# 2) 模拟主菜单状态：未进任何案件 → 存档必须被拦截
	gm.current_case_id = ""
	var blocked: Dictionary = await sm.save_to_slot(0)
	_check(blocked.get("error", true), "空 case_id 存档被拦截（返回错误而非静默写入）", str(blocked))

	# 3) 拦截必须发生在写盘之前：真实存档内容不能被空档覆盖
	var after_meta: Dictionary = sm.get_slot_meta(0)
	_check(after_meta.get("exists", false), "拦截后原存档仍存在")
	_check(str(after_meta.get("case_id", "")) == "case_blood_letter",
		"拦截后原存档 case_id 未被空值覆盖", str(after_meta.get("case_id", "")))
	_check(int(after_meta.get("timestamp", 0)) == int(before_meta.get("timestamp", -1)),
		"拦截后原存档时间戳未变（未发生写盘）")

	# 4) 空 case_id 的历史污染档应被视为"不存在"，以便云端权威副本回填
	var seed_file: String = sm.slot_path(0)
	var f = FileAccess.open(seed_file, FileAccess.READ)
	var payload = JSON.parse_string(f.get_as_text())
	f.close()
	payload["case_id"] = ""
	f = FileAccess.open(seed_file, FileAccess.WRITE)
	f.store_string(JSON.stringify(payload))
	f.close()
	var polluted_meta: Dictionary = sm.get_slot_meta(0)
	_check(not polluted_meta.get("exists", false), "空 case_id 污染档被视为不存在（可回填云端）")
	_check(not sm.has_any_save(), "空 case_id 污染档不计入「继续游戏」可用性")

	# 5) 登录态 + 主菜单：_sync_cloud_save 必须早退，不写档
	if api:
		gm.is_guest = false
		api.auth_token = "probe-fake-token"
		gm.current_case_id = ""
		await gm._sync_cloud_save()
		_check(not sm.has_any_save(), "_sync_cloud_save 在无案件时不写档（登录态主菜单）")
		gm.is_guest = true
		api.auth_token = ""

	# 收尾：清掉探针产生的本地档与离线队列，避免污染开发环境
	sm.clear_slot_local(0)
	if api:
		api.pending_requests.clear()
		api._save_pending_queue()

	print("")
	if failures.is_empty():
		print("NO_CASE_SAVE_GUARD_OK — 未进案件存档拦截与污染档降级全部通过（9 断言）")
		quit(0)
	else:
		print("NO_CASE_SAVE_GUARD_FAIL — ", failures.size(), " 项失败: ", failures)
		quit(1)
