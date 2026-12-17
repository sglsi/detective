extends Control

## 探针专用假场景（t_guest_gate.gd 用）
## 只实现真实游玩场景与 P0-5 约定的接续钩子 `_do_save()`：
## 行为与 scene1 / scene4~8 一致 —— 把自己场景状态交给 SaveSystem，并按真实结果提示。

## 种进度用的线索 id：必须是 data/clues/ 下真实存在的 .tres，
## 这样 discover_clue() 才会真的把条目塞进 discovered_clues（clue_count 才非零），
## 而不是造出「目录里没有」的假线索让断言空转。
const PLANT_CLUE_IDS := ["clue_note", "clue_pill", "clue_footprint"]

## 把「游客正在玩」的非零进度种进各子系统。全部走公开 API / 公开字段，
## 且这些字段都在 SaveManager._build_save_data() 的收集范围内：
##   discover_clue()             → discovered_clues / clue_count  → payload: clue_count + clue_states
##   collect_clue_from_catalog() → collected_clues                → payload: collected_clues
##   case_wall_state             → 案件级推理墙                     → payload: case_wall_state
func plant_playing_progress() -> void:
	if ClueSystem == null:
		return
	ClueSystem.clear_collected()
	for cid in PLANT_CLUE_IDS:
		ClueSystem.discover_clue(cid)
		ClueSystem.collect_clue_from_catalog(cid, "", "", true, "watson")
	# 推理墙节点用同一批线索 id，保证与线索集合自洽（真实场景也是先收线索再连边）
	var wall_nodes := {}
	for cid in PLANT_CLUE_IDS:
		wall_nodes[cid] = 1
	ClueSystem.case_wall_state = {
		"nodes": wall_nodes,
		"edges": [[PLANT_CLUE_IDS[0], PLANT_CLUE_IDS[1]], [PLANT_CLUE_IDS[1], PLANT_CLUE_IDS[2]]],
	}

func _do_save(slot: int = -1) -> void:
	var ids: Array = []
	if ClueSystem:
		for cid in ClueSystem.get_collected_ids("watson"):
			ids.append(cid)
	var res: Dictionary = await SaveSystem.request_save("scene1", 1, {"clue_ids": ids}, slot)
	if SaveManager:
		SaveManager.notify_result(res)
