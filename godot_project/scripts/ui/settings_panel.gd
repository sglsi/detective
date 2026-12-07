extends Control
class_name SettingsPanel

## SettingsPanel - 设置面板（维多利亚风格，纯代码构建，无 tscn 依赖）
## 三组：声音（BGM/SFX/主静音）｜默认难度（简单/普通/困难）｜退出（返回主菜单/退出登录/退出到桌面，Web 隐藏）
## 另保留原有 常规（全屏）开关。绑定 SettingsManager 真实键，改动即时持久化并应用。
## 关闭时发 closed 信号，由调用方 queue_free。
## show_menu_return=true：游戏内打开（提供「返回主菜单」）；主菜单打开时不显示该按钮。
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
var _menu_btn: Button
var _logout_btn: Button
var _quit_btn: Button
var _close_btn: Button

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

	# ── 退出组 ──
	_content.add_child(_header("退　出"))
	if show_menu_return:
		_menu_btn = _mk_btn("返回主菜单", _on_menu_return)
		_content.add_child(_menu_btn)
	if AuthManager and AuthManager.is_authenticated():
		_logout_btn = _mk_btn("退出登录（清空本地身份与当前进度）", _on_logout)
		_content.add_child(_logout_btn)
	if not OS.has_feature("web"):
		# 桌面端提供「退出到桌面」；Web 端浏览器禁止直接退出应用进程，隐藏该项
		_quit_btn = _mk_btn("退出到桌面", _on_quit)
		_content.add_child(_quit_btn)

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


func _on_menu_return() -> void:
	closed.emit()
	queue_free()
	SceneLoader.transition_to("res://scenes/main_menu.tscn")


func _on_logout() -> void:
	if AuthManager:
		AuthManager.logout()
	closed.emit()
	queue_free()
	if show_menu_return and SceneLoader:
		# 游戏内退出登录：清完本地身份回主菜单重新选择身份
		SceneLoader.transition_to("res://scenes/main_menu.tscn")


func _on_quit() -> void:
	get_tree().quit()


func _on_close() -> void:
	closed.emit()
	queue_free()