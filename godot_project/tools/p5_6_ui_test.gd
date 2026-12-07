extends SceneTree

# P5-6 体验收尾 — 主菜单云端存档链路 + 设置面板实例化测试（--script 模式，同步）
# - 主菜单云端存档链路（纯源码断言，不触网）：b0ba087 起云档判断重构为
#   _resume_or_start/_show_start_panel 内 await SaveManager.sync_from_server() 拉回云端再分流
# - 设置面板 SettingsPanel 可实例化并构建真实控件（绑定 SettingsManager 真实键）
# 注：main_menu.gd / settings_panel.gd 在 --script 下用裸名引用 autoload 全局（GameManager/SettingsManager 等），
#     直接 `MainMenu.new()` 会在依赖期编译时因全局不可见而失败；故改用运行时 load() 取类再 new()。
# 成功哨兵：P5_6_UI_OK

var started := false
var failures: Array[String] = []


func _process(_delta: float) -> bool:
	if started:
		return false
	started = true
	run_test()
	return false


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		print("  ✗ " + msg)
	else:
		print("  ✓ " + msg)


func run_test() -> void:
	# ---- 主菜单云端存档链路（b0ba087 起 _has_cloud_save 解析函数已废弃）----
	var MainMenuScript = load("res://scripts/ui/main_menu.gd")
	if MainMenuScript == null:
		failures.append("MainMenu 脚本加载失败")
	else:
		var mm = MainMenuScript.new()
		# 云存档判断已重构为「先 await SaveManager.sync_from_server() 拉回云端，
		# 再按本地存档分流」：游客/登录入口 _resume_or_start 与存档面板 _show_start_panel
		# 各有一个同步调用点。断言转向验证这两处同步链路存在。
		var menu_src = FileAccess.get_file_as_string("res://scripts/ui/main_menu.gd")
		check("func _resume_or_start" in menu_src, "游客入口 _resume_or_start 存在（云端同步后分流）")
		check("await SaveManager.sync_from_server()" in menu_src, "同步调用存在（启动找回云档 / 面板展示前同步）")
		check("APIManager.has_identity()" in menu_src, "同步前提：已获取云身份（防无身份空同步）")
		check("func _show_start_panel" in menu_src, "存档面板入口存在（登录/游客同权展示）")
		mm.free()

	# ---- 设置面板实例化（运行时 load + new，SettingsManager 全局此时可用）----
	var SettingsPanelScript = load("res://scripts/ui/settings_panel.gd")
	if SettingsPanelScript == null:
		failures.append("SettingsPanel 脚本加载失败")
	else:
		var sm = root.get_node_or_null("/root/SettingsManager")
		if sm == null:
			failures.append("SettingsManager 单例缺失")
		else:
			var panel = SettingsPanelScript.new()
			root.add_child(panel)
			# _ready 在 add_child 时同步触发，无需等待帧
			check(panel.get_child_count() >= 2, "设置面板实例化并构建控件（子节点≥2）")
			var music_val = float(sm.get_setting("music_volume"))
			check(abs(panel._music_slider.value / 100.0 - music_val) < 0.001,
				"音乐滑块初值同步 SettingsManager(music_volume=%.2f，滑块量程 0-100)" % music_val)
			panel.closed.connect(panel.queue_free)
			panel.queue_free()

	if failures.is_empty():
		print("P5_6_UI_OK — 主菜单云端存档链路 + 设置面板实例化全部通过（%d 断言）" % 6)
	else:
		print("P5_6_UI_FAIL: " + str(failures))
	quit()
