extends Node

## SettingsManager - 设置管理器
## 管理游戏设置：音视频、语言、难度偏好

var settings: Dictionary = {
	"master_volume": 1.0,
	"music_volume": 0.8,
	"music_enabled": true,
	"master_muted": false,
	"sfx_volume": 1.0,
	"voice_volume": 0.7,
	"resolution": "1920x1080",
	"fullscreen": false,
	"brightness": 0.5,
	"interface_language": "zh_CN",
	"subtitle_language": "zh_CN",
	"default_difficulty": DifficultyManager.Difficulty.NORMAL,
	"auto_save_enabled": true,
	"dialogue_speed": 1.0,
}

func _ready() -> void:
	_load_settings()
	# 启动时把已存音量重新应用到音频总线
	# （_load_settings 仅读入 settings 字典，不会自动 apply，导致读档后音量不生效）
	for key in ["master_volume", "music_volume", "music_enabled", "master_muted", "sfx_volume", "voice_volume"]:
		if settings.has(key):
			_apply_setting(key, settings[key])

func get_setting(key: String):
	return settings.get(key, null)

## 返回全部设置字典（供存档同步等场景使用）
func get_all_settings() -> Dictionary:
	return settings

func set_setting(key: String, value) -> void:
	settings[key] = value
	_apply_setting(key, value)
	_save_settings()
	SystemEventBus.emit_signal("settings_changed", key, value)

func _apply_setting(key: String, value) -> void:
	match key:
		"master_volume": AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(value))
		"music_volume": AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(value))
		"music_enabled":
			# 音乐总开关（喇叭按钮）：静音/取消静音 Music 总线，独立于音量滑块
			var mi := AudioServer.get_bus_index("Music")
			if mi >= 0:
				AudioServer.set_bus_mute(mi, not bool(value))
		"master_muted":
			# 主静音（设置面板）：静音 Master 总线，一票否决全部声音
			var mi0 := AudioServer.get_bus_index("Master")
			if mi0 >= 0:
				AudioServer.set_bus_mute(mi0, bool(value))
		"sfx_volume": AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(value))
		"voice_volume": AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Voice"), linear_to_db(value))
		"fullscreen":
			if value: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			else: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for key in settings:
		cfg.set_value("settings", key, settings[key])
	var err := cfg.save("user://settings.cfg")
	if err != OK:
		push_warning("[SettingsManager] 写设置失败 user://settings.cfg err=%d" % err)

func _load_settings() -> void:
	var cfg_exists := FileAccess.file_exists("user://settings.cfg")
	if cfg_exists:
		var cfg := ConfigFile.new()
		if cfg.load("user://settings.cfg") != OK:
			push_warning("[SettingsManager] 读设置失败 user://settings.cfg，使用默认值")
			return
		for key in cfg.get_section_keys("settings"):
			settings[key] = cfg.get_value("settings", key)
		return
	# 旧版 settings.json 一次性迁移：读入后转存为 cfg（成功即弃用 json）
	if FileAccess.file_exists("user://settings.json"):
		var file := FileAccess.open("user://settings.json", FileAccess.READ)
		if file == null:
			push_warning("[SettingsManager] 读旧设置失败 user://settings.json")
			return
		var json = JSON.parse_string(file.get_as_text())
		if json is Dictionary:
			for key in json:
				settings[key] = json[key]
			_save_settings()
		else:
			push_warning("[SettingsManager] 旧设置解析失败，忽略迁移")
