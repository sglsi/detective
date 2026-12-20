extends Control
class_name AuthPanel

## AuthPanel — 注册 / 登录面板
## 主菜单「注册 / 登录」入口的 UI，对接 AuthManager（/api/auth/* 端点）。
## 修复 Issue 3：原先 AuthManager 仅有逻辑、无 UI 入口；本面板补齐玩家侧注册/登录。

var _mode: String = "register"   # "register" 或 "login"
var _panel: Panel
var _title_label: Label
var _username_edit: LineEdit
var _email_edit: LineEdit
var _password_edit: LineEdit
var _phone_edit: LineEdit
var _submit_btn: Button
var _mode_btn: Button
var _status_label: Label

func _ready() -> void:
	_build_ui()
	_connect_auth()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_panel = Panel.new()
	_panel.size = Vector2(560, 540)
	_panel.position = Vector2(1920 / 2 - 280, 1080 / 2 - 270)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.08, 0.05, 0.98)
	sb.border_color = Color(0.6, 0.45, 0.2, 1.0)
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	_title_label = Label.new()
	_title_label.text = "📝 注册账号"
	_title_label.position = Vector2(30, 24)
	_title_label.add_theme_font_size_override("font_size", 30)
	_title_label.add_theme_color_override("font_color", Color(0.9, 0.8, 0.4, 1.0))
	_panel.add_child(_title_label)

	var vbox = VBoxContainer.new()
	vbox.position = Vector2(40, 90)
	vbox.size = Vector2(480, 360)
	vbox.add_theme_constant_override("separation", 14)
	_panel.add_child(vbox)

	_username_edit = _make_field("用户名", false)
	_email_edit = _make_field("邮箱（登录账号）", false)
	_password_edit = _make_field("密码", true)
	_phone_edit = _make_field("手机号（选填）", false)
	vbox.add_child(_username_edit)
	vbox.add_child(_email_edit)
	vbox.add_child(_password_edit)
	vbox.add_child(_phone_edit)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.size = Vector2(480, 40)
	_status_label.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", Color(0.9, 0.6, 0.4, 1.0))
	vbox.add_child(_status_label)

	_submit_btn = Button.new()
	_submit_btn.text = "注册"
	_submit_btn.size = Vector2(480, 56)
	_submit_btn.add_theme_font_size_override("font_size", 20)
	_submit_btn.pressed.connect(_on_submit_pressed)
	vbox.add_child(_submit_btn)

	_mode_btn = Button.new()
	_mode_btn.text = "已有账号？去登录"
	_mode_btn.size = Vector2(480, 44)
	_mode_btn.add_theme_font_size_override("font_size", 20)
	BtnIconCenter.apply_center(_mode_btn, "res://assets/ui/icons/person.png", 26, 8)
	_mode_btn.pressed.connect(_on_toggle_mode)
	vbox.add_child(_mode_btn)

	var back_btn = Button.new()
	back_btn.text = "返回主菜单"
	back_btn.position = Vector2(40, 470)
	back_btn.size = Vector2(480, 44)
	back_btn.pressed.connect(func(): queue_free())
	_panel.add_child(back_btn)

	# 依据当前 _mode 应用界面（解决 set_mode 在 _ready 前调用导致登录页显示成注册页的问题）
	_apply_mode()

func _make_field(placeholder: String, secret: bool) -> LineEdit:
	var ed = LineEdit.new()
	ed.placeholder_text = placeholder
	ed.size = Vector2(480, 48)
	ed.secret = secret
	ed.add_theme_font_size_override("font_size", 20)
	ed.gui_input.connect(_paste_into.bind(ed))
	return ed

func _paste_into(ev: InputEvent, ed: LineEdit) -> void:
	if ev is InputEventKey and ev.pressed and ev.ctrl_pressed and ev.keycode == KEY_V:
		ed.insert_text_at_caret(DisplayServer.clipboard_get())
		ev.accept()

func _connect_auth() -> void:
	if AuthManager:
		AuthManager.registration_success.connect(_on_registration_success)
		AuthManager.login_success.connect(_on_login_success)
		AuthManager.login_failed.connect(_on_login_failed)
		AuthManager.registration_failed.connect(_on_registration_failed)

func _on_toggle_mode() -> void:
	if _mode == "register":
		_mode = "login"
	else:
		_mode = "register"
	_apply_mode()

## 由外部（主菜单）直接设定模式
func set_mode(m: String) -> void:
	_mode = "register" if m != "login" else "login"
	_apply_mode()

## 根据当前 _mode 刷新所有模式相关 UI
## 节点尚未创建（_ready 之前被调用）时安全跳过，_build_ui 末尾会再次调用
func _apply_mode() -> void:
	if not is_instance_valid(_title_label):
		return
	if _mode == "login":
		_title_label.text = "🔑 登录账号"
		_submit_btn.text = "登录"
		_mode_btn.text = "没有账号？去注册"
		if _mode_btn.has_meta("icon_label"):
			(_mode_btn.get_meta("icon_label") as Label).text = _mode_btn.text
		_username_edit.visible = false
		_phone_edit.visible = false
	else:
		_title_label.text = "📝 注册账号"
		_submit_btn.text = "注册"
		_mode_btn.text = "已有账号？去登录"
		if _mode_btn.has_meta("icon_label"):
			(_mode_btn.get_meta("icon_label") as Label).text = _mode_btn.text
		_username_edit.visible = true
		_phone_edit.visible = true
	_status_label.text = ""

func _on_submit_pressed() -> void:
	# 防止重复点击（按钮已禁用时直接返回）
	if _submit_btn.disabled:
		return
	var email = _email_edit.text.strip_edges()
	var password = _password_edit.text
	if email == "" or password == "":
		_status_label.text = "请填写邮箱与密码"
		return
	_submit_btn.disabled = true
	_status_label.text = "正在提交…"

	# 独立看门狗：网络层（HTTPRequest）在个别 Web/WASM 环境下可能既不返回成功也不返回
	# 失败回调，导致面板永久卡在“正在提交…”。这里设 18s 兜底（略大于 APIManager 内部
	# 15s 超时）——若届时状态仍是“正在提交…”，强制恢复按钮并给出可操作提示。
	var settled := false
	var watchdog = get_tree().create_timer(18.0)
	watchdog.timeout.connect(func():
		if settled:
			return
		settled = true
		_submit_btn.disabled = false
		if _status_label.text == "正在提交…":
			_status_label.text = "请求超时：请确认后端已启动，并刷新页面后重试"
	)

	# 成功/失败信号到达时解除看门狗
	var _on_done = func(_a = null, _b = null):
		settled = true
	AuthManager.registration_success.connect(_on_done, CONNECT_ONE_SHOT)
	AuthManager.registration_failed.connect(_on_done, CONNECT_ONE_SHOT)
	AuthManager.login_success.connect(_on_done, CONNECT_ONE_SHOT)
	AuthManager.login_failed.connect(_on_done, CONNECT_ONE_SHOT)

	# 网络层 fire-and-forget；按钮解禁由上面的信号/看门狗负责，确保永不卡死。
	if _mode == "register":
		var username = _username_edit.text.strip_edges()
		var phone = _phone_edit.text.strip_edges()
		if username == "":
			username = email.split("@")[0]
		AuthManager.register(username, email, password, phone)
	else:
		AuthManager.login(email, password)

func _on_registration_success(_user_id: String, username: String) -> void:
	_status_label.text = "注册成功，正在保存本局进度…"
	_submit_btn.disabled = false
	_finish_auth("register", "✅ 注册成功：" + username)

func _on_login_success(_user_id: String, username: String) -> void:
	_status_label.text = "登录成功，正在核对云端进度…"
	_submit_btn.disabled = false
	_finish_auth("login", "✅ 登录成功：" + username)

func _on_login_failed(error: String) -> void:
	_status_label.text = "操作失败：" + error
	_submit_btn.disabled = false

func _on_registration_failed(error: String) -> void:
	_status_label.text = "操作失败：" + error
	_submit_btn.disabled = false

# ============ 游戏内入口（P0-4） ============

## 把面板挂到当前场景最上层并返回实例。用 CanvasLayer(layer=201) 承载，
## 避免被场景 HUD（工具栏 layer 128）与设置面板盖住；随场景切换自动销毁。
static func open_in_scene(tree: SceneTree, mode: String = "register") -> Control:
	if tree == null:
		return null
	var host: Node = tree.current_scene
	if host == null:
		host = tree.root
	var existed := host.get_node_or_null("AuthPanelLayer")
	if existed:
		host.remove_child(existed)
		existed.queue_free()
	var layer := CanvasLayer.new()
	layer.name = "AuthPanelLayer"
	layer.layer = 201
	host.add_child(layer)
	var script: GDScript = load("res://scripts/ui/auth_panel.gd")
	var panel: Control = script.new()
	panel.name = "AuthPanel"
	panel.set_mode(mode)
	layer.add_child(panel)
	return panel

# ============ 进度接续（P0-5） ============

## 注册 / 登录成功后的进度接续。核心保证：游客在游戏内注册后，
## 本局进度不会丢——直接让当前场景交出它自己的真实状态并存到新账号命名空间。
##   scene 无 _do_save（主菜单等）→ 跳过，不报错
##   login 且该账号云端已有档 → 必须让玩家二选一，不得静默覆盖任一方
func _finish_auth(kind: String, ok_msg: String) -> void:
	var tree := get_tree()
	var scene: Node = tree.current_scene if tree else null
	var suffix := ""
	if scene != null and scene.has_method("_do_save"):
		if kind == "login":
			var cloud: Array = await _cloud_saves()
			if not cloud.is_empty():
				_ask_cloud_or_local(scene, cloud)
				return
		suffix = await _save_current(scene)
	_show_result_and_close(ok_msg + suffix)

## 让当前场景把自己存进「新身份」的命名空间，返回可拼接到提示末的说明。
func _save_current(scene: Node) -> String:
	if SaveManager == null:
		return "\n存档系统不可用，本局进度暂未保存"
	# 离线注册（无令牌）：只存本机，不拿 X-Guest-ID 去写游客云端空间
	SaveManager.local_only_once = not (APIManager and APIManager.has_auth_token())
	await scene._do_save()
	SaveManager.local_only_once = false
	var r: Dictionary = SaveManager.last_save_result
	match str(r.get("status", "")):
		SaveManager.STATUS_SYNCED:
			return "\n本局进度已保存到你的账号"
		SaveManager.STATUS_QUEUED, SaveManager.STATUS_CLOUD_FAILED:
			return "\n已在本机保存，联网登录后自动同步"
		_:
			return "\n本局暂不可存（" + str(r.get("message", "当前界面不支持保存")) + "），请离开结算/转场界面后重试"

## 该账号云端已有的存档（只取有内容的），按时间倒序
func _cloud_saves() -> Array:
	if not APIManager or not APIManager.is_online or not APIManager.has_auth_token():
		return []
	if SaveManager == null:
		return []
	var res: Dictionary = await SaveManager.get_cloud_saves()
	if res.get("error", true):
		return []
	var saves = res.get("data", {}).get("saves", [])
	if not saves is Array:
		return []
	var out: Array = []
	for s in saves:
		if s is Dictionary and not str(s.get("case_id", "")).strip_edges().is_empty():
			out.append(s)
	# 云端列表按服务端时间倒序（客户端 timestamp 可能被玩家改过系统时间）；缺 updated_at 时回退 timestamp
	out.sort_custom(func(a, b):
		var sa := SaveManager.server_time_ms(str(a.get("updated_at", "")))
		var sb := SaveManager.server_time_ms(str(b.get("updated_at", "")))
		if sa != sb:
			return sa > sb
		return int(a.get("timestamp", 0)) > int(b.get("timestamp", 0)))
	return out

## 登录已有账号且云端有档：二选一，绝不静默覆盖
func _ask_cloud_or_local(scene: Node, cloud: Array) -> void:
	var newest: Dictionary = cloud[0]
	var dlg := ConfirmationDialog.new()
	dlg.title = "该账号已有云端存档"
	dlg.dialog_text = "云端已有一份进度（槽位 " + str(int(newest.get("slot", 0))) + " · " + str(newest.get("scene_id", "")) + "）。\n请选择要保留的进度：\n· 载入云端进度 —— 放弃本局当前的游客进度\n· 保留当前进度 —— 把本局进度存到你的账号（自动选槽位）"
	dlg.ok_button_text = "载入云端进度"
	dlg.cancel_button_text = "稍后再说"
	dlg.confirmed.connect(func(): _load_cloud_progress(newest))
	dlg.add_button("保留当前进度", true, "keep_local")
	dlg.custom_action.connect(func(action: StringName):
		if action == &"keep_local":
			dlg.queue_free()
			_keep_local_progress(scene))
	dlg.canceled.connect(func():
		dlg.queue_free()
		_show_result_and_close("✅ 登录成功。存档暂未变动，可在读档面板选择要用的进度"))
	add_child(dlg)
	dlg.popup_centered()

func _load_cloud_progress(meta: Dictionary) -> void:
	var slot := int(meta.get("slot", 0))
	var scene_id := str(meta.get("scene_id", ""))
	if GameManager:
		GameManager.current_slot = slot
	# 必须真去云端取：load_slot() 是本地优先，本地有同槽文件时会直接读本机旧副本。
	# 拉取失败与「云端没有这份档」在当前 API 里不可区分（_fetch_slot_from_server 把
	# 错误折叠成 {}），统一提示重试，不假装已载入。
	var ok: bool = await SaveManager.load_slot_from_cloud(slot)
	_show_result_and_close("✅ 已载入云端进度" if ok else "未能从云端读取存档，请稍后重试")
	if ok and scene_id != "":
		var path := "res://scenes/" + scene_id + ".tscn"
		if ResourceLoader.exists(path) and SceneLoader:
			SceneLoader.transition_to(path)

func _keep_local_progress(scene: Node) -> void:
	var suffix := await _save_current(scene)
	# 玩家已选定「保留当前进度」：此时再显式同步，把账号其余槽位补进本地缓存
	if SaveManager and APIManager and APIManager.is_online and APIManager.has_auth_token():
		await SaveManager.sync_from_server(true)
	_show_result_and_close("✅ 登录成功" + suffix)

func _show_result_and_close(msg: String) -> void:
	if UIManager:
		UIManager.show_notification(msg)
	# 稍作延迟让玩家看到成功提示，再关闭面板
	await get_tree().create_timer(1.0).timeout
	queue_free()
