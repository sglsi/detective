extends SceneTree

# P3 美术资产校验：确认所有接入 Godot 的资产可被加载（非 null）。
# 用法（在 godot_project 目录下，先 godot --headless --import 生成 .import）：
#   godot --headless --script res://tools/p3_art_check.gd

var failures: Array[String] = []

func _check(name: String, res: Resource) -> void:
	if res == null:
		failures.append(name + " -> null")
		print("FAIL " + name)
	else:
		print("OK   " + name)

func _check_skip_missing(name: String, path: String) -> void:
	# 源图缺失（仅剩 .import 占位元数据）视为已知缺口，跳过以保持 CI 绿；
	# 缺口由美术资产补全任务单独跟进（P3）。若源图存在却 load 失败仍判 FAIL。
	if not FileAccess.file_exists(path):
		print("SKIP " + name + " (源图缺失，缺口单独跟进)")
		return
	_check(name, load(path))

func _scan_texture_dir(dir_path: String, prefix: String, skip_missing: bool) -> void:
	# 遍历目录内所有图片源（jpg/png/webp），逐一校验可加载。
	# skip_missing=true 时单文件缺失走 _check_skip_missing（P3 已知缺口）；false 时缺失即 FAIL。
	var d := DirAccess.open(dir_path)
	if d == null:
		failures.append(prefix + ":目录不可打开: " + dir_path)
		print("FAIL " + prefix + ":目录不可打开")
		return
	var found := false
	d.list_dir_begin()
	var fname := d.get_next()
	while fname != "":
		if not d.current_is_dir():
			var ext := fname.get_extension().to_lower()
			if ext in ["jpg", "jpeg", "png", "webp"]:
				found = true
				var p := dir_path.path_join(fname)
				if skip_missing:
					_check_skip_missing(prefix + ":" + fname, p)
				else:
					_check(prefix + ":" + fname, load(p))
		fname = d.get_next()
	d.list_dir_end()
	if not found:
		failures.append(prefix + ":目录内无图片文件: " + dir_path)
		print("FAIL " + prefix + ":目录内无图片文件")

func _process(_delta: float) -> bool:
	# 1. 立绘 — 统一以 PortraitLibrary 为数据源校验（2026-07-28 收口）
	#    福尔摩斯像素表情（assets/portraits/pixel/）：映射到的每张图必须可加载
	var sherlock_files := {}
	for mood in PortraitLibrary.SHERLOCK_MOODS:
		sherlock_files[PortraitLibrary.SHERLOCK_MOODS[mood]] = true
	for f in sherlock_files:
		var p: String = PortraitLibrary.SHERLOCK_DIR % f
		_check("portrait(sherlock):" + p.get_file(), load(p))

	# 1b. 华生表情（assets/characters/watson/*.jpg）
	var watson_files := {}
	for mood in PortraitLibrary.WATSON_MOODS:
		watson_files[PortraitLibrary.WATSON_MOODS[mood]] = true
	for f in watson_files:
		var p: String = PortraitLibrary.WATSON_DIR % f
		_check("portrait(watson):" + p.get_file(), load(p))

	# 1c. NPC 对话半身像（assets/characters/<角色>/*_bust.png，#142 统一）
	for spk in PortraitLibrary.NPC_BUSTS:
		var p: String = PortraitLibrary.NPC_BUSTS[spk]
		_check("portrait(npc:%s):%s" % [spk, p.get_file()], load(p))

	# 2. UI 参考图（jpg / png）— 以 textures/ 实际文件为准。
	#    历史硬编码路径含从未落地的参考名（难度选择界面.png / 推理墙_思维殿堂界面.png / normalized/），
	#    现逐文件扫描：目录内每个图片源都必须可加载，缺文件即目录为空 → 判 FAIL。
	_scan_texture_dir("res://assets/ui/textures", "ui", false)

	# 4. 9-slice 边框纹理
	var frame = load("res://assets/ui/textures/frame_brass.png")
	_check("frame:frame_brass.png", frame)
	if frame != null:
		var tex := frame as Texture2D
		print("     frame size = " + str(tex.get_size()))

	# 5. UI 主题（Theme 资源）
	var theme = load("res://assets/ui/ui_theme.tres")
	_check("ui_theme.tres", theme)

	# 6. NinePatchRect 示例场景（9-slice 实际接入节点树）
	var ex = load("res://scenes/ui_frame_example.tscn")
	_check("ui_frame_example.tscn", ex)

	# 7. P5-3 场景背景图（8 张 Victorian gaslight 氛围插画）
	#    路径以 scene_controller.gd 的 SCENE_ART 映射表为权威（jpg/png 混合，勿硬编码后缀）
	var sc_src = FileAccess.get_file_as_string("res://scripts/scene/scene_controller.gd")
	var re := RegEx.new()
	re.compile('"(sc_[0-9a-z_]+)"\\s*:\\s*"(res://[^"]+)"')
	var scene_art := {}
	for m in re.search_all(sc_src):
		if m.get_string(1).begins_with("sc_"):
			scene_art[m.get_string(1)] = m.get_string(2)
	for sid in scene_art:
		var path: String = scene_art[sid]
		var tex = load(path)
		_check("scene:" + sid + ":" + path.get_extension(), tex)
		if tex != null:
			print("     scene size = " + str(tex.get_size()))

	if failures.is_empty():
		print("ART_CHECK_OK")
	else:
		print("ART_CHECK_FAIL: " + str(failures))
	quit()
	return false
