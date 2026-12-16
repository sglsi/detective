extends Node

## UIManager - UI管理器
## 管理界面栈、屏幕切换、UI元素显隐
## 遵循可隐藏框架设计：按 H 键可隐藏所有 UI 元素

enum UIScreen {
	NONE,
	MAIN_MENU,
	GAME_HUD,
	REASONING_WALL,
	TIMELINE,
	INVENTORY,
	NOTEBOOK,
	SETTINGS,
	REGISTER,
	DIALOGUE,
	MAP,
	CASE_SELECT
}

var screen_stack: Array = []
var is_ui_visible: bool = true

## 游客转场自动存档的「整局只提示一次」标记（会话级，autoload 常驻，跨场景保留）
var _guest_save_prompt_shown: bool = false

func _ready() -> void:
	pass

func open_screen(screen: UIScreen) -> void:
	if screen_stack.has(screen):
		return
	screen_stack.append(screen)
	UIEventBus.emit_signal("screen_opened", screen)

func close_screen(screen: UIScreen) -> void:
	screen_stack.erase(screen)
	UIEventBus.emit_signal("screen_closed", screen)

func close_top_screen() -> void:
	if screen_stack.is_empty():
		return
	var top = screen_stack.pop_back()
	UIEventBus.emit_signal("screen_closed", top)

func is_screen_open(screen: UIScreen) -> bool:
	return screen_stack.has(screen)

func toggle_ui() -> void:
	is_ui_visible = not is_ui_visible
	UIEventBus.emit_signal("ui_visibility_changed", is_ui_visible)

func show_notification(message: String, duration: float = 3.0) -> void:
	UIEventBus.emit_signal("show_notification", message, duration)

## 警告类提示（橙红字色）：负向反馈（保存失败等）不要和普通提示同色，否则玩家分不清。
func show_warning(message: String, duration: float = 4.0) -> void:
	UIEventBus.emit_signal("show_warning", message, duration)

## 游客存档统一提示（P0-2）：必须带可点的「立即注册」入口，不能只是一句文本。
## once=true 用于转场自动存档这类高频静默点——整局游客会话只弹一次，避免每次换场都打断。
func show_guest_save_prompt(message: String = "", once: bool = false) -> void:
	if once and _guest_save_prompt_shown:
		return
	if once:
		_guest_save_prompt_shown = true
	_present_guest_prompt(message)

## 跨场景安全版（转场点专用）：调用方马上会被 scene 切换销毁，若当场弹窗只会闪一下、
## 或被随场景一起销毁（玩家点「立即注册」时面板随即消失）。故把展示推迟到新场景就绪后，
## 由 UIManager（autoload 常驻）来弹。
func show_guest_save_prompt_deferred(message: String = "", once: bool = true, delay: float = 1.0) -> void:
	if once and _guest_save_prompt_shown:
		return
	if once:
		_guest_save_prompt_shown = true
	await get_tree().create_timer(delay).timeout
	_present_guest_prompt(message)

func _present_guest_prompt(message: String) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var host: Node = tree.current_scene
	if host == null:
		host = tree.root
	var old := host.get_node_or_null("GuestSavePrompt")
	if old:
		host.remove_child(old)
		old.queue_free()
	var p = (load("res://scripts/ui/guest_save_prompt.gd") as GDScript).new()
	p.name = "GuestSavePrompt"
	p.configure(message if message.strip_edges() != "" else GUEST_SAVE_TEXT)
	host.add_child(p)

## 游客被拦的默认文案（与 SaveManager.GUEST_BLOCKED_TEXT 保持同一句）
const GUEST_SAVE_TEXT := "游客模式不支持存档。注册账号后即可保存进度。"
