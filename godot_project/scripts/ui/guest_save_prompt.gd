extends CanvasLayer

## GuestSavePrompt — 游客存档统一提示（P0-2）
##
## 产品规则：游客不允许存档（鼓励注册）。因此凡是游客点保存/读档，都必须给出
## **明确、可操作**的提示，而不是静默跳过，也不是一条没有后续的文本横幅。
## 面板提供「立即注册」按钮，直接打开游戏内注册面板（P0-4 的 AuthPanel）。
##
## 生命周期：由 UIManager.show_guest_save_prompt() 实例化到**当前场景**，随场景切换销毁。
## 用 CanvasLayer(layer=200) 承载，确保盖住场景 HUD（工具栏在 layer 128）与设置面板。

const LAYER := 200

const _GOLD := Color(0.92, 0.82, 0.45)
const _GOLD_DIM := Color(0.78, 0.62, 0.28)
const _PAPER := Color(0.85, 0.78, 0.62)
const _BG := Color(0.13, 0.10, 0.07, 0.98)

var _message := "游客模式不支持存档。注册账号后即可保存进度。"

func configure(message: String) -> void:
	if message.strip_edges() != "":
		_message = message

func _ready() -> void:
	layer = LAYER
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var fw := 760.0
	var fh := 330.0
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(fw, fh)
	var sb := StyleBoxFlat.new()
	sb.bg_color = _BG
	sb.border_color = _GOLD_DIM
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var title := Label.new()
	title.text = "游客模式"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", _GOLD)
	title.position = Vector2(36, 28)
	title.size = Vector2(fw - 72, 42)
	panel.add_child(title)

	var body := Label.new()
	body.text = _message
	body.add_theme_font_size_override("font_size", 20)
	body.add_theme_color_override("font_color", _PAPER)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.position = Vector2(36, 92)
	body.size = Vector2(fw - 72, 96)
	panel.add_child(body)

	var hint := Label.new()
	hint.text = "注册账号后，本局进度可直接保存到你的账号，不会丢。"
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.62, 0.55, 0.42))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.position = Vector2(36, 194)
	hint.size = Vector2(fw - 72, 46)
	panel.add_child(hint)

	var row := HBoxContainer.new()
	row.position = Vector2(36, fh - 96)
	row.size = Vector2(fw - 72, 52)
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)

	var reg := _mk_btn("立即注册", true)
	reg.pressed.connect(_on_register)
	row.add_child(reg)

	var close := _mk_btn("知道了", false)
	close.pressed.connect(_on_close)
	row.add_child(close)

func _mk_btn(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(200, 52)
	b.add_theme_font_size_override("font_size", 19)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.42, 0.31, 0.10) if primary else Color(0.16, 0.12, 0.08)
	normal.border_color = _GOLD if primary else _GOLD_DIM
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(6)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.52, 0.39, 0.13) if primary else Color(0.20, 0.15, 0.10)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", pressed)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_color_override("font_color", _GOLD)
	return b

func _on_register() -> void:
	var tree := get_tree()
	queue_free()
	# 复用闲置但完整的 AuthPanel，挂到当前场景最上层（P0-4）
	AuthPanel.open_in_scene(tree, "register")

func _on_close() -> void:
	queue_free()
