extends Control

## 探针专用假场景（t_guest_gate.gd 用）
## 只实现真实游玩场景与 P0-5 约定的接续钩子 `_do_save()`：
## 行为与 scene1 / scene4~8 一致 —— 把自己场景状态交给 SaveSystem，并按真实结果提示。

func _do_save(slot: int = -1) -> void:
	var ids: Array = []
	if ClueSystem:
		for cid in ClueSystem.get_collected_ids("watson"):
			ids.append(cid)
	var res: Dictionary = await SaveSystem.request_save("scene1", 1, {"clue_ids": ids}, slot)
	if SaveManager:
		SaveManager.notify_result(res)
