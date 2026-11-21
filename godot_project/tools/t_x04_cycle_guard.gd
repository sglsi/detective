extends SceneTree
## X04 环兜底回归：建边拦截（A）+ 布局断环（B）——T1~T5。
## 修 1（2026-11-21）：T3 depth 推导不再把 parent_of[k]=="" 当真实节点""
##  （空父直视为根：depth[k]=0；父不在键表=真根；再沿 child 方向 BFS 传播）。
## 修 2（2026-11-21）：断环日志按 _cycle_cut_sig 去重，同场景连续重算只打一次。
## T4 坐标基线为 bee529c 实测：H1=(960,740)、c1=(1340,740)、dx=380。

var _fail := 0
var _pass := 0

func _check(name: String, cond: bool, detail := "") -> void:
	if cond:
		_pass += 1
		print("[OK] %s%s" % [name, "" if detail == "" else "  | " + detail])
	else:
		_fail += 1
		print("[FAIL] %s%s" % [name, "" if detail == "" else "  | " + detail])

func _initialize() -> void:
	await process_frame
	await _t1_short_cycle()
	await _t2_long_cycle()
	await _t3_old_save_cycle()
	await _t4_control()
	await _t5_relate_cycle()
	print("===== X04 环兜底回归: %d 通过 / %d 失败 =====" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

# ---------- T1 短环：connect_nodes 建 H1→c1 再 c1→H1 ----------
func _t1_short_cycle() -> void:
	print("===== T1 短环 =====")
	var rw = await _make_rw()
	var r1: bool = rw._rel_ctl.connect_nodes("H1", "c1", "support")
	var r2: bool = rw._rel_ctl.connect_nodes("c1", "H1", "support")
	var n: int = rw._rel_ctl.get_relations().size()
	_check("T1 首条 H1→c1 允许", r1)
	_check("T1 反向 c1→H1 被拒(闭环)", not r2, "返回=%s" % str(r2))
	_check("T1 relations 最终 1 条", n == 1, "实际=%d" % n)
	rw.queue_free()
	await process_frame

# ---------- T2 长环：H1→c1, c1→H2, H2→H1 ----------
func _t2_long_cycle() -> void:
	print("===== T2 长环 =====")
	var rw = await _make_rw()
	var r1: bool = rw._rel_ctl.connect_nodes("H1", "c1", "support")
	var r2: bool = rw._rel_ctl.connect_nodes("c1", "H2", "support")
	var r3: bool = rw._rel_ctl.connect_nodes("H2", "H1", "support")
	var n: int = rw._rel_ctl.get_relations().size()
	_check("T2 前两条允许", r1 and r2)
	_check("T2 第三条 H2→H1 被拒(闭环)", not r3, "返回=%s" % str(r3))
	_check("T2 relations 最终 2 条", n == 2, "实际=%d" % n)
	rw.queue_free()
	await process_frame

# ---------- T3 旧存档 2-环：直接 build 环 relations ----------
func _t3_old_save_cycle() -> void:
	print("===== T3 旧存档 2-环 =====")
	var gv2 = load("res://scripts/clue/graph_view_controller.gd").new()
	root.add_child(gv2)
	await process_frame
	var data := _make_data([
		{"from": "H1", "to": "c1", "kind": "support"},
		{"from": "c1", "to": "H1", "kind": "support"},
	])
	var t0: int = Time.get_ticks_msec()
	gv2.build(data)
	gv2._rebuild_graph()
	for i in 6:
		await process_frame
	var t1: int = Time.get_ticks_msec()
	var po: Dictionary = gv2._layout._build_parent_of()

	# depth 推导（修 1）：空父直视为根，不把 "" 入队当节点
	var depth := {}
	var q := []
	for k in po.keys():
		var p: String = str(po[k])
		if p == "":
			depth[k] = 0
			q.append(k)
		elif not po.has(p):
			depth[p] = 0
			q.append(p)
	var guard := 0
	while q.size() > 0 and guard < po.size() + 16:
		guard += 1
		var u: String = q.pop_back()
		for c in po.keys():
			if str(po[c]) == u and not depth.has(c):
				depth[c] = depth[u] + 1
				q.append(c)

	var dH: Array = gv2._layout._descendants("H1")
	var dC: Array = gv2._layout._descendants("c1")
	_check("T3 parent_of 无互指", not (str(po.get("c1", "")) == "H1" and str(po.get("H1", "")) == "c1"),
		"parent_of=%s" % str(po))
	_check("T3 depth[c1]==0（空父即根，修 1）", depth.get("c1", -1) == 0, "depth=%s" % str(depth))
	_check("T3 depth[H1]==1", depth.get("H1", -1) == 1, "depth=%s" % str(depth))
	_check("T3 _descendants 不再互含", not (dH.has("c1") and dC.has("H1")),
		"d(H1)=%s d(c1)=%s" % [str(dH), str(dC)])
	_check("T3 build+rebuild < 500ms", (t1 - t0) < 500, "耗时=%dms" % (t1 - t0))

	# 修 2 实测：同一场景额外重算 3 次，断环 print 不应重复（stdout 计数在 shell 侧核对）
	var sig0: String = gv2._layout._cycle_cut_sig
	for i in 3:
		gv2._layout._build_parent_of()
	_check("T3 重算 3 次签名不变(_cycle_cut_sig)", gv2._layout._cycle_cut_sig == sig0,
		"sig=%s" % sig0)
	gv2.queue_free()
	await process_frame

# ---------- T4 对照组：单边 H1→c1 ----------
func _t4_control() -> void:
	print("===== T4 对照组 =====")
	var gv = await _build_scene([
		{"from": "H1", "to": "c1", "kind": "support"},
	])
	var po: Dictionary = gv._layout._build_parent_of()
	var nc: Dictionary = gv._node_center.duplicate()
	var h: Vector2 = nc.get("H1", Vector2(-1, -1))
	var c: Vector2 = nc.get("c1", Vector2(-1, -1))
	_check("T4 parent_of={c1:H1} 与基线一致", str(po.get("c1", "")) == "H1" and not po.has("H1"),
		"po=%s" % str(po))
	_check("T4 H1 坐标(960,740) 与基线一致", h.distance_to(Vector2(960, 740)) < 0.1, "H1=%s" % str(h))
	_check("T4 c1 坐标(1340,740) 与基线一致", c.distance_to(Vector2(1340, 740)) < 0.1, "c1=%s" % str(c))
	_check("T4 dx≈380 与基线一致", absf(absf(h.x - c.x) - 380.0) < 1.0, "dx=%.2f" % absf(h.x - c.x))
	gv.queue_free()
	await process_frame

# ---------- T5 relate 环：不进树，允许成环 ----------
func _t5_relate_cycle() -> void:
	print("===== T5 relate 环 =====")
	var rw = await _make_rw()
	var r1: bool = rw._rel_ctl.connect_nodes("c1", "c2", "relate")
	var r2: bool = rw._rel_ctl.connect_nodes("c2", "c1", "relate")
	var n: int = rw._rel_ctl.get_relations().size()
	_check("T5 relate c1→c2 允许", r1)
	_check("T5 relate c2→c1 允许(不进树)", r2)
	_check("T5 relations 2 条", n == 2, "实际=%d" % n)
	rw.queue_free()
	await process_frame

# ---------- 装配 ----------
func _make_rw():
	var RW = load("res://scripts/clue/reasoning_wall.gd")
	var rw = RW.new()
	var clues := [
		{"id": "c1", "name": "线索一", "correct": true, "relation_tags": []},
		{"id": "c2", "name": "线索二", "correct": true, "relation_tags": []},
	]
	var hypo := {"title": "凶手是谁", "description": "",
		"battle": {"hypotheses": [
			{"id": "H1", "text": "假设", "correct": true},
			{"id": "H2", "text": "假设2", "correct": true},
		], "contradictions": []}}
	var state := {}
	rw.setup(clues, hypo, Callable(), Callable(), 1, Callable(), state, Callable(), true, 4)
	root.add_child(rw)
	await process_frame
	return rw

func _make_data(relations: Array) -> Dictionary:
	return {
		"clues": [
			{"id": "c1", "name": "线索一", "image": "res://assets/scenes/sc02_street.png",
				"anchor": "c1", "correct": true, "associated": true, "related_npcs": []},
		],
		"hypo": {"title": "x", "case_name": "x", "chain_id": "1",
			"battlefield": {"hypotheses": [], "contradictions": []}},
		"persons": [], "focus_person": "",
		"difficulty": 1, "editable": true, "verdict": -1,
		"case_wide": true, "relations_passthrough": true,
		"relations": relations,
		"state_store": {
			"graph_tutorial_seen": true,
			"graph_placed_clues": ["c1"],
			"graph_derived_conclusions": [],
			"graph_nodes": [
				{"id": "H1", "kind": "hypo", "label": "H1", "sub": "推断"},
			],
		},
	}

func _build_scene(relations: Array):
	var gv = load("res://scripts/clue/graph_view_controller.gd").new()
	root.add_child(gv)
	await process_frame
	gv.build(_make_data(relations))
	gv._rebuild_graph()
	for i in 6:
		await process_frame
	return gv