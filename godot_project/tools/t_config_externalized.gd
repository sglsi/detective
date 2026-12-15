extends SceneTree

## 回归：配置外置——基地址与知识库远端地址必须来自配置，不得再残留 127.0.0.1:3001。
## 用法：godot --headless --script res://tools/t_config_externalized.gd

var failures: Array = []

func _check(ok: bool, name: String, detail: String = "") -> void:
	if ok:
		print("[PASS] ", name, (" " + detail) if detail else "")
	else:
		failures.append(name + (" " + detail if detail else ""))
		print("[FAIL] ", name, " ", detail)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame

	var api = root.get_node_or_null("APIManager")
	if api == null:
		print("[FATAL] APIManager 不可用")
		quit(1)
		return
	var cfg = root.get_node_or_null("APIConfig")
	if cfg == null:
		print("[FATAL] APIConfig 不可用")
		quit(1)
		return

	# 1) base_url 已被 APIConfig 接管（不再是文件里的裸默认值）
	var expected: String = str(cfg.get_base_url())
	_check(api.base_url == expected, "base_url == APIConfig.get_base_url()",
		"base_url=%s expected=%s" % [api.base_url, expected])
	_check(api.base_url != "", "base_url 非空", api.base_url)

	# 2) 端口已纠正为 3000，且全链路不再出现过时的 3001
	if OS.has_feature("web"):
		_check(api.base_url.begins_with("http"), "Web: base_url 为页面 origin", api.base_url)
	else:
		_check(api.base_url.ends_with(":3000"), "桌面/编辑器 base_url 端口为 3000", api.base_url)
		_check(not api.base_url.contains(":3001"), "base_url 不含过时端口 3001", api.base_url)
		_check(api._base() == api.base_url, "_base() 非 Web 下等于 base_url", api._base())
		_check(str(ProjectSettings.get_setting("application/config/api_base_url", "")).ends_with(":3000"),
			"project.godot api_base_url 已为 3000")
		_check(str(cfg.DEV_BASE_URL).ends_with(":3000"), "APIConfig.DEV_BASE_URL 端口为 3000", str(cfg.DEV_BASE_URL))
		_check(str(cfg.WEB_PREVIEW_BACKEND_PORT) == "3000", "APIConfig.WEB_PREVIEW_BACKEND_PORT == 3000")

	# 3) Web 端请求路径仍必须是同源相对路径（不因 base_url 变成绝对地址而跨域）
	if OS.has_feature("web"):
		_check(api._base() == "", "Web: _base() 返回空串走同源", api._base())

	# 4) knowledge/remote_base 已落到 project.godot，且与代码兜底常量一致
	var kb_remote: String = str(ProjectSettings.get_setting("knowledge/remote_base", ""))
	_check(kb_remote != "", "project.godot 定义了 knowledge/remote_base", kb_remote)
	var kb = root.get_node_or_null("KnowledgeBaseSystem")
	if kb != null:
		_check(kb_remote == str(kb.KB_DEFAULT_REMOTE_BASE),
			"knowledge/remote_base 与代码兜底常量一致", "%s vs %s" % [kb_remote, str(kb.KB_DEFAULT_REMOTE_BASE)])

	print("")
	if failures.is_empty():
		print("[OK] 配置外置回归全部通过")
		quit(0)
	else:
		print("[FAILED] ", failures.size(), " 项失败")
		for f in failures:
			print("  - ", f)
		quit(1)
