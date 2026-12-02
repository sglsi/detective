extends SceneTree

# P5-3 场景美术端到端验证
# 验证 scene_controller.gd 已将占位 ColorRect 替换为 TextureRect + 真实美术资源，
# 且 8 个场景背景图均能被 Godot 加载；另校验 SCENE_ART 映射表全表路径真实存在，
# 防止「表里写了 jpg 但磁盘只有 png」这类资源失联回归（sc_02_garden 曾中招）。

var failures: Array[String] = []

func _check(name: String, cond: bool, msg: String = "") -> void:
	if cond:
		print("OK   " + name)
	else:
		print("FAIL " + name + ((" — " + msg) if msg else ""))
		failures.append(name)

func _process(_delta: float) -> bool:
	var sc = FileAccess.get_file_as_string("res://scripts/scene/scene_controller.gd")
	
	# 1. 代码层：映射表存在、TextureRect 接入、占位方法已移除
	_check("SCENE_ART 映射表存在", "SCENE_ART :=" in sc)
	_check("TextureRect 接入", "TextureRect.new()" in sc)
	_check("_draw_placeholder 已移除", not ("_draw_placeholder" in sc))
	_check("SCENE_ART 覆盖 8 场景", sc.count("sc_0") >= 8)
	
	# 2. 资源层：从 SCENE_ART 映射表解析每个场景的真实路径（表内即为权威），
	#    逐场景验证文件存在且可加载——不再硬编码 .png/.jpg 后缀
	var art_paths := {}
	var re := RegEx.new()
	re.compile('"(sc_[0-9a-z_]+)"\\s*:\\s*"(res://[^"]+)"')
	for m in re.search_all(sc):
		if m.get_string(1).begins_with("sc_"):
			art_paths[m.get_string(1)] = m.get_string(2)
	var scene_ids = [
		"sc_01_lab", "sc_02_garden", "sc_03_indoor", "sc_04_police",
		"sc_05_parlor", "sc_06_apartment", "sc_07_hotel", "sc_08_finale",
	]
	_check("SCENE_ART 覆盖 8 场景", scene_ids.all(func(id): return art_paths.has(id)))
	for sid in scene_ids:
		var path: String = art_paths.get(sid, "")
		_check("scene_exists:" + sid, FileAccess.file_exists(path))
		if not path.is_empty() and ResourceLoader.exists(path):
			var tex = load(path)
			_check("scene_load:" + sid, tex != null and tex is Texture2D)
		else:
			_check("scene_load:" + sid, false, "ResourceLoader.exists false: " + path)

	# 3. 一致性：SCENE_ART 表内每条路径都必须真实存在（防表↔磁盘失联回归）
	for sid in art_paths:
		_check("art_consistency:" + sid, FileAccess.file_exists(art_paths[sid]),
			"表内路径不可加载: " + art_paths[sid])

	if failures.is_empty():
		print("SCENE_ART_OK")
	else:
		print("SCENE_ART_FAIL: " + str(failures))
	quit()
	return false
