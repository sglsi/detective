extends Control
class_name SettingsPanel

## SettingsPanel - 设置面板（维多利亚风格，纯代码构建，无 tscn 依赖）
## 三组：声音（BGM/SFX/主静音）｜默认难度（简单/普通/困难）｜退出（退出当前游戏/退出登录）
## 另保留原有 常规（全屏）开关。绑定 SettingsManager 真实键，改动即时持久化并应用。
## 关闭时发 closed 信号，由调用方 queue_free。
## show_menu_return=true：游戏内打开（提供「退出当前游戏」：已登录/游客身份先存档再退，无身份弹确认）；
## 主菜单打开时不显示该按钮。此处「退出」= 结束当前局返回主菜单，不是退出到桌面（浏览器禁止关页，桌面端也不提供退出应用）。
## 退出登录：清除账号身份并返回登录界面，与「退出当前游戏」语义区分。
## extra_lines：调用方注入的只读场景信息行（游戏内 "设置" 面板原有内容），非空时渲染为「场景信息」。

signal closed

var show_menu_return := false
var extra_lines: Array[String] = []

var _bg: Panel
var _title: Label
var _content: VBoxContainer
var _music_slider: HSlider
var _sfx_slider: HSlider
var _music_pct: Label
var _sfx_pct: Label
var _master_mute: CheckButton
var _diff_btns: Array[Button] = []
var _full_toggle: CheckButton
var _auto_save_toggle: CheckButton
var _exit_game_btn: Button
var _logout_btn: Button
var _auth_btn: Button
var _close_btn: Button
var _exit_confirm: ConfirmationDialog
var _exiting := false

const _GOLD := Color(0.92, 0.82, 0.45)
const _GOLD_DIM := Color(0.78, 0.62, 0.28)
const _PAPER := Color(0.85, 0.78, 0.62)
const _BG := Color(0.13, 0.10, 0.07, 0.97)


func _ready() -> void:
	add_to_group("settings_modal")
	_build_ui()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# 半透明遮罩，聚焦设置面板
	_bg = Panel.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_bg.modulate = Color(0, 0, 0, 0.55)
	add_child(_bg)

	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(520, 0)
	frame.size = Vector2(520, 0)
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var sb := StyleBoxFlat.new()
	sb.bg_color = _BG
	sb.border_color = _GOLD_DIM
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(8)
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_content.add_theme_constant_override("separation", 6)
	frame.add_child(_content)

	_title = Label.new()
	_title.text = "设    置"
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", _GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(_title)

	_content.add_child(_spacer(6))

	# ── 声音组 ──
	_content.add_child(_header("声　音"))
	_music_slider = _mk_row_slider("BGM 音量", 0)
	_sfx_slider = _mk_row_slider("音效音量", 1)

	_master_mute = CheckButton.new()
	_master_mute.text = "主静音（关闭全部声音）"
	_master_mute.button_pressed = bool(SettingsManager.get_setting("master_muted"))
	_master_mute.toggled.connect(_on_master_mute_toggled)
	_content.add_child(_master_mute)

	# ── 默认难度组（只影响新开局，不改正在进行的局）──
	_content.add_child(_header("默 认 难 度"))
	var diff_hint := Label.new()
	diff_hint.text = "仅影响之后新开的案件，不改变正在进行中的一局"
	diff_hint.add_theme_font_size_override("font_size", 13)
	diff_hint.add_theme_color_override("font_color", Color(0.60, 0.55, 0.45))
	_content.add_child(diff_hint)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 10)
	var group := ButtonGroup.new()
	var names := ["简单", "普通", "困难"]
	var current_diff := DifficultyManager.Difficulty.NORMAL
	if SettingsManager.get_setting("default_difficulty") != null:
		current_diff = clampi(int(SettingsManager.get_setting("default_difficulty")), 0, 2)
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = (i == current_diff)
		b.add_theme_font_size_override("font_size", 17)
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_stylebox_override("normal", _btn_sb(false))
		b.add_theme_stylebox_override("hover", _btn_sb(false))
		b.add_theme_stylebox_override("pressed", _btn_sb(true))
		b.add_theme_color_override("font_color", _GOLD)
		b.pressed.connect(func(): _on_difficulty_selected(i))
		diff_row.add_child(b)
		_diff_btns.append(b)
	_content.add_child(diff_row)

	# ── 常规组（保留原有全屏开关）──
	_content.add_child(_header("常　规"))
	_full_toggle = CheckButton.new()
	_full_toggle.text = "全屏"
	_full_toggle.button_pressed = bool(SettingsManager.get_setting("fullscreen"))
	_full_toggle.toggled.connect(_on_full_toggled)
	_content.add_child(_full_toggle)
	# 自动存档开关（save_manager.gd auto_save/web_flush_save 读的就是这个设置；游客不适用）
	_auto_save_toggle = CheckButton.new()
	_auto_save_toggle.text = "自动存档（关键节点与切后台时自动保存）"
	_auto_save_toggle.button_pressed = bool(SettingsManager.get_setting("auto_save_enabled"))
	_auto_save_toggle.toggled.connect(_on_auto_save_toggled)
	_content.add_child(_auto_save_toggle)

	# ── 账号组（仅游客可见）──
	# 游客不允许存档（产品规则），必须在游戏内就能注册/登录，否则只能「退出当前游戏」
	# 回主菜单——那会销毁本局场景（进度归零的风险）。此入口复用闲置的 AuthPanel。
	if show_menu_return and AuthManager and AuthManager.is_guest():
		_content.add_child(_header("账　号"))
		_auth_btn = _mk_btn("注册 / 登录（可保存进度）", _on_open_auth)
		_content.add_child(_auth_btn)

	# ── 退出组 ──
	_content.add_child(_header("退　出"))
	# 「退出当前游戏」= 结束本局返回主菜单（游戏内才有当前局）。
	# 已登录 → 先自动存档再退；游客 → 弹确认（游客进度不落盘，退出即丢）。
	if show_menu_return:
		_exit_game_btn = _mk_btn("退出当前游戏（结束本局，返回主菜单）", _on_exit_game)
		_content.add_child(_exit_game_btn)
	# 「退出登录」与「退出当前游戏」语义严格区分：只清账号身份与本地会话，不结束本局叙事。
	if AuthManager and AuthManager.is_authenticated():
		_logout_btn = _mk_btn("退出登录（清除账号身份，返回登录界面）", _on_logout)
		_content.add_child(_logout_btn)

	# ── 场景信息（游戏内注入，只读展示）──
	if not extra_lines.is_empty():
		_content.add_child(_header("场 景 信 息"))
		var info := Label.new()
		info.text = "\n".join(extra_lines)
		info.add_theme_font_size_override("font_size", 15)
		info.add_theme_color_override("font_color", _PAPER)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_content.add_child(info)

	_content.add_child(_spacer(10))
	_close_btn = _mk_btn("关    闭", _on_close)
	_content.add_child(_close_btn)


## 带名称标签 + 百分比读数的音量行；idx 0=BGM 1=SFX
func _mk_row_slider(title_text: String, idx: int) -> HSlider:
	var row := VBoxContainer.new()
	var top := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = title_text
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", _PAPER)
	top.add_child(lbl)
	var pct := Label.new()
	pct.add_theme_font_size_override("font_size", 16)
	pct.add_theme_color_override("font_color", _GOLD)
	top.add_child(pct)
	row.add_child(top)

	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 100.0
	sl.step = 1.0
	if idx == 0:
		sl.value = float(SettingsManager.get_setting("music_volume")) * 100.0
		sl.value_changed.connect(_on_music_changed)
		_music_pct = pct
	else:
		sl.value = float(SettingsManager.get_setting("sfx_volume")) * 100.0
		sl.value_changed.connect(_on_sfx_changed)
		_sfx_pct = pct
	pct.text = "%d%%" % int(round(sl.value))
	sl.custom_minimum_size = Vector2(0, 30)
	row.add_child(sl)
	_content.add_child(row)
	return sl


func _header(text: String) -> Label:
	var h := Label.new()
	h.text = "✦  " + text
	h.add_theme_font_size_override("font_size", 19)
	h.add_theme_color_override("font_color", _GOLD)
	return h


func _mk_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_stylebox_override("normal", _btn_sb(false))
	b.add_theme_stylebox_override("hover", _btn_sb(false))
	b.add_theme_stylebox_override("pressed", _btn_sb(true))
	b.add_theme_color_override("font_color", _GOLD)
	b.pressed.connect(cb)
	return b


func _btn_sb(pressed: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.15, 0.10) if pressed else Color(0.16, 0.12, 0.08)
	sb.border_color = _GOLD_DIM
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	return sb


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _pct(v: float) -> String:
	return "%d%%" % int(round(v))


# ── 事件 ──

func _on_music_changed(v: float) -> void:
	SettingsManager.set_setting("music_volume", v / 100.0)
	if _music_pct:
		_music_pct.text = _pct(v)


func _on_sfx_changed(v: float) -> void:
	SettingsManager.set_setting("sfx_volume", v / 100.0)
	if _sfx_pct:
		_sfx_pct.text = _pct(v)


func _on_master_mute_toggled(on: bool) -> void:
	SettingsManager.set_setting("master_muted", on)


func _on_difficulty_selected(idx: int) -> void:
	SettingsManager.set_setting("default_difficulty", idx)
	for i in _diff_btns.size():
		_diff_btns[i].button_pressed = (i == idx)


func _on_full_toggled(on: bool) -> void:
	SettingsManager.set_setting("fullscreen", on)


func _on_auto_save_toggled(on: bool) -> void:
	SettingsManager.set_setting("auto_save_enabled", on)


## 「退出当前游戏」：结束本局返回主菜单。已登录 → 先存档再退；游客 → 弹确认（进度不落盘）。
func _on_exit_game() -> void:
	if _exiting:
		return
	if _can_autosave():
		await _exit_with_save()
		return
	_confirm_exit_lose_progress()


## 仅登录用户可自动存档：游客不允许存档（产品规则）。
## 原先这里对「有稳定游客身份的游客」返回 true，退出前会静默写一份 guest 档——
## 与「游客不存档」冲突，也让玩家误以为进度已保存。
func _can_autosave() -> bool:
	return AuthManager != null and AuthManager.is_authenticated()


## 游客在游戏内注册/登录（P0-4）：先关掉设置面板，避免盖住 AuthPanel
func _on_open_auth() -> void:
	closed.emit()
	queue_free()
	AuthPanel.open_in_scene(get_tree(), "register")


func _exit_with_save() -> void:
	_exiting = true
	if SaveManager:
		var r: Dictionary = await SaveManager.save_game()
		if r.get("error", false):
			push_warning("[settings] 退出前存档失败: " + str(r.get("message", "unknown")))
		SaveManager.notify_result(r)
	closed.emit()
	queue_free()
	if SceneLoader:
		SceneLoader.transition_to("res://scenes/main_menu.tscn")


## 不可存身份（游客）：弹确认，明确提示「退出将丢失本局进度」，并指向游戏内注册入口。
func _confirm_exit_lose_progress() -> void:
	if _exit_confirm:
		return
	_exit_confirm = ConfirmationDialog.new()
	_exit_confirm.title = "退出当前游戏"
	_exit_confirm.dialog_text = "游客模式进度不会保存，退出后将丢失本局进度。\n注册账号后即可保存进度——可先取消，在「账号」里注册。\n\n仍要退出吗？"
	_exit_confirm.ok_button_text = "继续退出"
	_exit_confirm.cancel_button_text = "取消"
	_exit_confirm.confirmed.connect(_do_exit)
	_exit_confirm.canceled.connect(func():
		_exit_confirm.queue_free()
		_exit_confirm = null)
	add_child(_exit_confirm)
	_exit_confirm.popup_centered()


func _do_exit() -> void:
	closed.emit()
	queue_free()
	if SceneLoader:
		SceneLoader.transition_to("res://scenes/main_menu.tscn")


func _on_logout() -> void:
	if AuthManager:
		AuthManager.logout()
	closed.emit()
	queue_free()
	if show_menu_return and SceneLoader:
		# 游戏内退出登录：清完本地身份回主菜单重新选择身份
		SceneLoader.transition_to("res://scenes/main_menu.tscn")


func _on_close() -> void:
	closed.emit()
	queue_free()