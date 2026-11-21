extends SceneTree
## X04 循环引用现状实测：量化环对布局的实际破坏
## 场景 A（无环对照组）/ B（H1↔c1 2-环），用真实 layout 跑，不靠读代码推断。
## 装配模板：tools/diag_deepu2.gd

var OUT := []

func _initialize() -> void:
	await process_frame
	await _scenario("A·无环", [
		{"from": "H1", "to": "c1", "kind": "support"},
	])
	await _scenario("B·2-环", [
		{"from": "H1", "to": "c1", "kind": "support"},
		{"from": "c1", "to": "H1", "kind": "support"},
	])
	_connect_nodes_probe()
	for s in OUT:
		print(s)
	quit(0)

func _scenario(tag: String, relations: Array) -> void:
	print("===== 场景 %s =====" % tag)
	var gv = load("res://scripts/clue/graph_view_controller.gd").new()
	root.add_child(gv)
	await process_frame
	var data := {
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
	var t0: int = Time.get_ticks_msec()
	gv.build(data)
	gv._rebuild_graph()
	for i in 6:
		await process_frame
	var t1: int = Time.get_ticks_msec()
	OUT.append("[%s] build+rebuild 耗时: %d ms" % [tag, t1 - t0])

	# 1) _build_parent_of() 完整返回
	var po: Dictionary = gv._layout._build_parent_of()
	OUT.append("[%s] parent_of: %s" % [tag, str(po)])

	# 2) 按 parent_of 反推 depth（BFS，根 depth=0）
	var depth := {}
	var q := []
	var roots := []
	for k in po.keys():
		var p: String = po[k]
		if not po.has(p):
			depth[p] = 0
			q.append(p)
			roots.append(p)
	if q.is_empty():
		OUT.append("[%s] depth BFS: 推不出——无入度为 0 的根（%s 上所有节点互指成环）" % [tag, tag])
	else:
		var guard := 0
		while q.size() > 0 and guard < po.size() + 16:
			guard += 1
			var u: String = q.pop_back()
			for c in po.keys():
				if po[c] == u and not depth.has(c):
					depth[c] = depth[u] + 1
					q.append(c)
		OUT.append("[%s] depth: %s (roots=%s)" % [tag, str(depth), str(roots)])

	# 3) _node_center 坐标 + dx/dy
	var nc: Dictionary = gv._node_center.duplicate()
	OUT.append("[%s] _node_center keys: %s" % [tag, str(nc.keys())])
	OUT.append("[%s] _node_center: %s" % [tag, str(nc)])
	var p1: Vector2 = nc.get("H1", Vector2(-9, -9))
	var p2: Vector2 = nc.get("c1", Vector2(-9, -9))
	OUT.append("[%s] H1=(%.1f,%.1f) c1=(%.1f,%.1f) dx=%.2f dy=%.2f (同列判据: dx 极小)"
		% [tag, p1.x, p1.y, p2.x, p2.y, absf(p1.x - p2.x), absf(p1.y - p2.y)])

	# 4) _descendants
	var dH: Array = gv._layout._descendants("H1")
	var dC: Array = gv._layout._descendants("c1")
	OUT.append("[%s] _descendants(H1)=%s _descendants(c1)=%s 互含: c1∈d(H1)=%s, H1∈d(c1)=%s"
		% [tag, str(dH), str(dC), dC.has("H1") or dH.has("c1"), dC.has("H1") and dH.has("c1")])
	# 更准确的互含判据分别给出
	OUT.append("[%s] drag-guard: _descendants(c1).has(H1)=%s | _descendants(H1).has(c1)=%s"
		% [tag, dC.has("H1"), dH.has("c1")])

	# 5) 耗时已打印；6) SCRIPT ERROR 由引擎 stderr 带出
	gv.queue_free()
	await process_frame

func _connect_nodes_probe() -> void:
	print("===== 独立验证: connect_nodes 建环 =====")
	var RW = load("res://scripts/clue/reasoning_wall.gd")
	var rw = RW.new()
	var clues := [{"id": "c1", "name": "线索一", "correct": true, "relation_tags": []}]
	var hypo := {"title": "凶手是谁", "description": "",
		"battle": {"hypotheses": [{"id": "H1", "text": "假设", "correct": true}], "contradictions": []}}
	var state := {}
	rw.setup(clues, hypo, Callable(), Callable(), 1, Callable(), state, Callable(), true, 4)
	var ra: bool = rw._rel_ctl.connect_nodes("H1", "c1", "support")
	var rb: bool = rw._rel_ctl.connect_nodes("c1", "H1", "support")
	var n: int = rw._rel_ctl.get_relations().size()
	OUT.append("[connect] H1→c1=%s | c1→H1=%s | 最终 relations=%d 条: %s"
		% [ra, rb, n, str(rw._rel_ctl.get_relations())])