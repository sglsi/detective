extends SceneTree

## 设置面板改造验证探针（--script 模式）
## 覆盖：音量滑块 0-100 实测总线 db、主静音、难度默认值（不改当前局 + 新开局初始）、退出按钮显隐
## 成功哨兵：SETTINGS_PROBE_OK

var started := false
var failures: Array[String] = []


func _process(_delta: float) -> bool:
	if started:
		return false
	started = true
	_run()
	return false


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		print("  ✗ " + msg)
	else:
		print("  ✓ " + msg)


func _run() -> void:
	var sm = root.get_node_or_null("/root/SettingsManager")
	# 本探针会把 default_difficulty 改成 HARD 验证持久化；结束时必须还原，
	# 否则 user://settings.cfg 残留 HARD 会让后续测试（如 test_badge_system 的「无提示大师」）误判
	var orig_def_diff: int = int(sm.get_setting("default_difficulty")) if sm else 1
	if sm == null:
		failures.append("SettingsManager 单例缺失")
	else:
		# 1) 滑块初始值 = music_volume * 100（0-100 量程）
		var sp = (load("res://scripts/ui/settings_panel.gd") as GDScript).new()
		root.add_child(sp)
		var mv = float(sm.get_setting("music_volume"))
		check(abs(sp._music_slider.value - mv * 100.0) < 0.5, "BGM 滑块初值 %.1f == music_volume(%.2f)*100" % [sp._music_slider.value, mv])
		check(abs(sp._sfx_slider.value - float(sm.get_setting("sfx_volume")) * 100.0) < 0.5, "SFX 滑块初值 %.1f == sfx_volume(%.2f)*100" % [sp._sfx_slider.value, float(sm.get_setting("sfx_volume"))])

		# 2) 拖动 BGM 滑块（设 40）→ AudioServer Music bus 实际 db 变化
		var music_bus := AudioServer.get_bus_index("Music")
		var before := AudioServer.get_bus_volume_db(music_bus)
		sp._music_slider.value = 40.0
		await process_frame
		var expect_db := linear_to_db(0.4)
		var now := AudioServer.get_bus_volume_db(music_bus)
		check(abs(now - expect_db) < 0.01 and abs(now - before) > 0.01, "BGM 滑块 40 → Music bus db %.3f ≈ linear_to_db(0.4)=%.3f（变前 %.3f）" % [now, expect_db, before])

		# 3) 主静音开关 → Master bus mute 生效（重复点按恢复）
		var master_bus := AudioServer.get_bus_index("Master")
		sp._master_mute.button_pressed = true
		await process_frame
		check(AudioServer.is_bus_mute(master_bus), "主静音开 → Master bus muted=true")
		sp._master_mute.button_pressed = false
		await process_frame
		check(not AudioServer.is_bus_mute(master_bus), "主静音关 → Master bus muted=false")
		# 还原 BGM 音量，避免污染后续断言
		sp._music_slider.value = mv * 100.0
		await process_frame

		# 4) 难度三档：默认档高亮 = SettingsManager.default_difficulty
		check(sp._diff_btns.size() == 3, "难度三档按钮齐全")
		var def_diff := int(sm.get_setting("default_difficulty"))
		check(sp._diff_btns[def_diff].button_pressed, "默认档 %d 高亮" % def_diff)

		# 5) 选「困难」→ default_difficulty 写 2；当前局难度（模拟进行中的局）不被改
		var dm = root.get_node_or_null("/root/DifficultyManager")
		if dm:
			dm.set_difficulty(0)  # 模拟当前局 EASY
		sp._diff_btns[2].pressed.emit()
		await process_frame
		check(int(sm.get_setting("default_difficulty")) == 2, "选困难 → default_difficulty=2")
		if dm:
			check(int(dm.current_difficulty) == 0, "正在进行中的局难度不被改（仍 EASY）")
		# 配置持久化到 user://settings.cfg
		check(FileAccess.file_exists("user://settings.cfg"), "user://settings.cfg 已生成")
		var cfg := ConfigFile.new()
		cfg.load("user://settings.cfg")
		check(cfg.get_value("settings", "default_difficulty") == 2, "settings.cfg 持久化 default_difficulty=2")
		check(cfg.get_value("settings", "master_muted") == false, "settings.cfg 持久化 master_muted=false")

		# 6) 新开局初始值：难度选择界面预置默认难度（走 tscn 保证 @onready 节点齐全）
		var ds_scene = load("res://scenes/difficulty_select.tscn")
		if ds_scene and dm:
			var ds = ds_scene.instantiate()
			root.add_child(ds)
			await process_frame
			check(int(dm.current_difficulty) == 2, "难度选择界面预置默认 HARD（新开局初始值）")
			ds.queue_free()
			await process_frame
		sp.queue_free()
		await process_frame

		# 7) 退出组显隐
		var sp2 = (load("res://scripts/ui/settings_panel.gd") as GDScript).new()
		root.add_child(sp2)
		check(sp2._close_btn != null, "关闭按钮存在")
		check(sp2.get("_quit_btn") == null, "不提供「退出到桌面」（浏览器禁止关页，桌面端也不退出应用）")
		check(sp2._exit_game_btn == null, "主菜单打开不显示「退出当前游戏」（无当前局）")
		var auth = root.get_node_or_null("/root/AuthManager")
		var logged: bool = false
		if auth and auth.has_method("is_authenticated"):
			logged = bool(auth.call("is_authenticated"))
		check(sp2._logout_btn == null and not logged, "无登录态不显示「退出登录」")
		sp2.queue_free()
		await process_frame

		var sp3 = (load("res://scripts/ui/settings_panel.gd") as GDScript).new()
		sp3.show_menu_return = true
		root.add_child(sp3)
		check(sp3._exit_game_btn != null, "游戏内打开显示「退出当前游戏」")
		check(sp3._exit_game_btn.text.contains("退出当前游戏") and sp3._exit_game_btn.text.contains("返回主菜单"), "「退出当前游戏」文案与登出语义区分（结束本局/返回主菜单）")

		# 8) 无身份确认弹窗：直接触发确认路径，验证弹窗与取消行为（不触发 SceneLoader）
		sp3._confirm_exit_lose_progress()
		await process_frame
		check(sp3._exit_confirm != null, "无身份点退出 → 弹出 ConfirmationDialog")
		if sp3._exit_confirm:
			check(sp3._exit_confirm.dialog_text.contains("丢失本局进度"), "确认文案含「丢失本局进度」：" + sp3._exit_confirm.dialog_text)
			sp3._exit_confirm.canceled.emit()
			await process_frame
			check(sp3._exit_confirm == null, "取消 → 弹窗关闭，面板仍在")
			check(is_instance_valid(sp3), "取消 → 面板未退出")
		check(sp3.has_method("_exit_with_save"), "存档路径方法 _exit_with_save 存在（已登录先存再退）")
		# 分支判定：登录用户 → 存档再退；游客一律不存档（产品规则：游客不存档，退出弹确认丢进度提示）
		if auth:
			auth.current_auth_state = auth.AuthState.LOGGED_IN
			check(sp3._can_autosave(), "已登录 → _can_autosave=true（退出先存档）")
			auth.current_auth_state = auth.AuthState.GUEST
			check(not sp3._can_autosave(), "游客态 _can_autosave=false（游客不存档，走确认丢进度分支）")
		sp3.queue_free()
		await process_frame

		# 9) 退出动作可用性：logout 调用不抛错、状态回落 GUEST；SceneLoader 依赖就绪
		if auth:
			var prev_state = auth.current_auth_state
			auth.logout()
			check(auth.is_guest(), "退出登录调用成功（状态回落 GUEST，原 %s）" % str(prev_state))
		var sl = root.get_node_or_null("/root/SceneLoader")
		check(sl != null, "SceneLoader 就绪（返回主菜单依赖）")
		check(sl.has_method("transition_to"), "SceneLoader.transition_to 可用")

	if sm:
		sm.set_setting("default_difficulty", orig_def_diff)
		var dm = root.get_node_or_null("/root/DifficultyManager")
		if dm and dm.has_method("reset_to_default"):
			dm.reset_to_default()

	if failures.is_empty():
		print("SETTINGS_PROBE_OK")
	else:
		print("SETTINGS_PROBE_FAIL: " + str(failures))
	quit()