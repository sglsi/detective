extends RefCounted
class_name RelationCycle

## X04 环检测与断边（2026-11-21）。
## 布局树只吃 support/target 两类边（_build_parent_of 只遍历这两类）；
## relate/oppose/contradict 不进布局树，允许成环。

## 从 to_id 出发，沿 relations 中 kind ∈ {support,target} 的边（from→to 方向）走，
## 能否回到 from_id。能则说明追加 from→to 会让推理链闭合成环。
## BFS + visited，节点 < 100，无需优化。from==to 由调用方先行拦截。
static func would_create_cycle(relations: Array, from_id: String, to_id: String) -> bool:
	var adj := {}
	for r in relations:
		var k: String = str(r.get("kind", ""))
		if k != "support" and k != "target":
			continue
		var f: String = str(r.get("from", ""))
		var t: String = str(r.get("to", ""))
		if f == "" or t == "":
			continue
		if not adj.has(f):
			adj[f] = []
		if not (t in adj[f]):
			adj[f].append(t)
	var visited := {}
	var q: Array = [to_id]
	while q.size() > 0:
		var u: String = q.pop_front()
		if visited.has(u):
			continue
		visited[u] = true
		if u == from_id:
			return true
		for v in adj.get(u, []):
			if not visited.has(v):
				q.append(v)
	return false

## parent_cand（child -> [parents]）断环：DFS 沿 child→parent 边走，遇栈上祖先即删回边。
## 遍历按 key 排序保证确定性；循环直至每一连通域都无环。
## 返回被删边列表，每项 {"child": ..., "parent": ...}（即从 parent_cand[child] 中移除的父）。
static func break_cycles(parent_cand: Dictionary) -> Array:
	var cut: Array = []
	var color := {}   # 0 未访问 / 1 栈上 / 2 完成
	var order: Array = parent_cand.keys()
	order.sort()
	for child in order:
		if color.get(child, 0) == 0:
			_visit(child, parent_cand, color, cut)
	return cut


static func _visit(node: String, parent_cand: Dictionary, color: Dictionary, cut: Array) -> void:
	color[node] = 1
	var ps: Array = parent_cand.get(node, [])
	ps.sort()
	var i := 0
	while i < ps.size():
		var p: String = ps[i]
		var st: int = color.get(p, 0)
		if st == 1:
			ps.remove_at(i)
			cut.append({"child": node, "parent": p})
		else:
			if st == 0:
				_visit(p, parent_cand, color, cut)
			i += 1
	color[node] = 2