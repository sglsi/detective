extends Control

## NotificationSystem — 全局通知系统（autoload 单例，autoload 名即 NotificationSystem，
## 注意不要在此声明 class_name NotificationSystem，否则会与同名 autoload 单例冲突导致解析错误）
## 常驻于视口顶部的居中条幅，接收 UIEventBus "show_notification" 信号并淡出显示。
##
## 修复：原先本脚本依赖场景内 $NotificationLabel 子节点，但 NotificationSystem 从未被
## 任何 autoload 或 .tscn 实例化，导致 UIManager.show_notification() 发出的信号无人接收，
## 所有「只发通知」的按钮（观察/对话/工具/知识库/笔记/保存）点击后毫无可见反馈，
## 表现为「点击按钮无反应」。现改为 autoload 常驻层，在 _ready 中动态创建 UI。

var _label: Label
var _tween: Tween

const TEXT_COLOR := Color(1.0, 0.95, 0.82, 1.0)
const WARN_COLOR := Color(1.0, 0.48, 0.36, 1.0)

## 云端同步失败横幅的节流：同一会话内 30s 只提示一次，避免自动存档连环失败刷屏
const SYNC_FAIL_TOAST_INTERVAL_MS := 30000
var _last_sync_fail_toast_ms: int = 0
## 实际展示过的同步失败横幅次数（探针/诊断用）
var sync_fail_toasts: int = 0

func _ready() -> void:
	# 常驻通知层：全屏覆盖、鼠标穿透（不拦截交互）、置于最上层
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 4096
	process_mode = Node.PROCESS_MODE_ALWAYS

	_label = Label.new()
	_label.name = "NotificationLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_label.offset_top = 18
	_label.offset_bottom = 72
	_label.add_theme_font_size_override("font_size", 24)
	_label.add_theme_color_override("font_color", TEXT_COLOR)
	_label.modulate.a = 0
	add_child(_label)

	if UIEventBus:
		UIEventBus.connect("show_notification", show_notification)
		UIEventBus.connect("show_warning", show_warning)
	# 云端同步失败必须让玩家看见：原先该信号全项目无监听者，
	# 存档只写进本机而 UI 照旧提示「已保存」。
	if SaveManager and SaveManager.has_signal("save_sync_failed"):
		SaveManager.save_sync_failed.connect(_on_save_sync_failed)
	# 登录过期必须在任何场景都看得见：原先只有主菜单接了 session_expired，
	# 场景内是静默降级为游客（云端存档/自动存档停摆而玩家毫无察觉）。
	if AuthManager and AuthManager.has_signal("session_expired"):
		AuthManager.session_expired.connect(_on_session_expired)

func show_notification(message: String, duration: float = 2.5) -> void:
	_display(message, duration, TEXT_COLOR)

func show_warning(message: String, duration: float = 4.0) -> void:
	_display(message, duration, WARN_COLOR)

## 后台（自动存档/切场景）同步失败：非阻塞横幅 + 节流
func _on_save_sync_failed(_error: String = "") -> void:
	var now := Time.get_ticks_msec()
	if _last_sync_fail_toast_ms != 0 and now - _last_sync_fail_toast_ms < SYNC_FAIL_TOAST_INTERVAL_MS:
		return
	_last_sync_fail_toast_ms = now
	sync_fail_toasts += 1
	_display("云端同步失败，进度已保存在本机", 4.0, WARN_COLOR)

## 登录过期（已降级游客）：明确提示重新登录；内存进度由 AuthManager 保留不清空
func _on_session_expired(message: String = "") -> void:
	var msg := message.strip_edges()
	if msg == "":
		msg = "登录已过期，请重新登录"
	_display(msg + "（当前进度已保留，重新登录后可继续云存档）", 8.0, WARN_COLOR)

func _display(message: String, duration: float, color: Color) -> void:
	if not is_instance_valid(_label):
		return
	_label.text = message
	_label.add_theme_color_override("font_color", color)
	_label.modulate.a = 1

	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(duration)
	_tween.tween_property(_label, "modulate:a", 0.0, 0.5)
