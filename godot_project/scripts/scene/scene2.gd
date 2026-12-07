extends DetectiveScene
## Scene 2 — 劳瑞斯顿花园街3号 · 案发现场（室外）
## 架构：继承统一框架 DetectiveScene（与场景三完全一致，所有机制在基类中）。
## 本文件只提供「内容」：热点、对话、推理假设、面板文案、流程分支。
## 设计依据：02_血字的研究_场景设计与流程 §10 + 03_关卡设计稿 §3.3

enum Phase { ARRIVAL, DETECTIVE_DIALOGUE, OBSERVE, REASONING, TRANSITION }

# ── 2026-09 场景二重构：三张新实拍图取代原合成图 sc_02_garden.png ──
# 流程：街道勘查(车辙/马蹄印 c201-204, sc02_street) → 房屋外墙转场(福尔摩斯由远及近推镜演出, sc02_facade)
#      → 花园通道勘查(脚印 c205-206 / 鞋印尺寸 c209-210 / 往返行踪 c211, sc02_path) → 推理。
# street/path 已裁为 16:9(1024×576)，STRETCH_KEEP_ASPECT_COVERED 铺满 1920×1080 无裁切，
# 故热点 svg 坐标 ×1920/1080 即 1920×1080 场景坐标，且锚点归一化 = 场景归一化一一对应。
# 可视区 y 50~850（dialogue_bar 从 850 开始），热点 bottom 必须 < 850。

const STREET_HOTSPOTS = [
	# ── 勘查对象A：车轮印迹（街道图 · 车行道中部地带）──
	{"id":"c201","attribute_tags":["直接物证"],"label":"碾轧的花草","x":1307,"y":735,"w":150,"h":42,
	 "desc":"路边草地被压过了——两道平行的印子，草地上有两道平行的凹痕，像是车轮碾轧留下的。有马车在此停靠过。","tool":"none",
	 "image":"res://assets/scenes/sc02_street.png","anchor":"c201","relation_tags":["H2-01"],"related_npcs":["KILLER"]},
	{"id":"c202","attribute_tags":["直接物证"],"label":"平行车轮印","x":885,"y":649,"w":150,"h":42,
	 "desc":"用卷尺测量：前后两组车轮印的轴距约6英尺10英寸（82英寸），轮宽约2英寸，压痕最深处约1.2英寸。查知识库·伦敦马车类型：出租四轮马车（brougham型）轴距约6英尺10英寸，私家大型马车约8英尺6英寸、公共马车更长——轴距越短转弯半径越小，才能在伦敦小巷里穿行调头，这是一辆出租马车。","tool":"卷尺",
	 "image":"res://assets/scenes/sc02_street.png","anchor":"c202","relation_tags":["H2-01"]},
	{"id":"c203","attribute_tags":["直接物证"],"label":"右前蹄新蹄铁","x":1000,"y":821,"w":150,"h":42,
	 "desc":"放大镜下：四个蹄铁磨损程度不同——右前蹄铁特别新，边缘锐利，亮得像刚从铁匠铺出来的；其余三个有不同程度磨损。这匹马的右前蹄铁是最近换的。","tool":"none",
	 "image":"res://assets/scenes/sc02_street.png","anchor":"c203","relation_tags":["H2-02"]},
	{"id":"c204","attribute_tags":["直接物证"],"label":"马蹄印迹零乱","x":770,"y":789,"w":150,"h":42,
	 "desc":"蹄印方向散乱，有迂回和停顿痕迹，非正常行进路线——如果有人驾驭，马不会走得这么乱。赶车的不在车上，马曾无人看管：马车夫很可能进了那栋房子。","tool":"none",
	 "image":"res://assets/scenes/sc02_street.png","anchor":"c204","relation_tags":["H2-03","C2-02"]},
	# ── Q3 困难观察级干扰（巡逻警马蹄印）：correct=false，简单模式过滤剔除、普通30%、困难70%概率出现 ──
	{"id":"c207","attribute_tags":["直接物证"],"label":"另一组蹄印","x":560,"y":470,"w":150,"h":42,
	 "desc":"泥地里另有一组蹄印——蹄铁磨损均匀，大小也与那匹马不同。这是巡逻警马的蹄印：警方昨夜到场后留下的，并非来客留下的痕迹。别把它和那匹拉车的马蹄印混为一谈。","tool":"none",
	 "image":"res://assets/scenes/sc02_street.png","anchor":"c207","relation_tags":[],"correct":false,"silent":true},
]

# ── 勘查对象C：步伐距离（花园通道图 · 中央通道）──
const PATH_HOTSPOTS = [
	{"id":"c205","attribute_tags":["直接物证"],"label":"两组不同脚印","x":731,"y":584,"w":150,"h":42,
	 "desc":"泥地里有两组明显不同的脚印，彼此挨得很近、并肩而行，部分叠在另一部分上面（有先后顺序），且都在警察脚印之下——案发当晚有两个人来过。放大镜下看鞋形：一组鞋头方钝、个头大（方头靴）；一组鞋底窄尖、体态轻（尖头漆皮靴）。方头靴多为干体力活的人穿，漆皮靴多为体面人士。","tool":"卷尺",
	 "image":"res://assets/scenes/sc02_path.png","anchor":"c205","relation_tags":["H2-04","H2-06","H2-08","C2-01"]},
	{"id":"c206","attribute_tags":["直接物证"],"label":"步伐距离差异","x":923,"y":735,"w":150,"h":42,
	 "desc":"卷尺测量步长（一左一右两个脚印之间的距离）：方头靴约2.6~2.9英尺，尖头漆皮靴约2.4~2.7英尺。查知识库·步长与身高（步长约为身高的0.45倍，贝蒂荣）：2.75英尺→身高约6英尺（183cm）；2.55英尺→身高约5英尺8英寸（172cm）。两串脚印的步长差出一档——一个更高大，一个稍矮些，但都是成年男子。","tool":"卷尺",
	 "image":"res://assets/scenes/sc02_path.png","anchor":"c206","relation_tags":["H2-04","H2-05"]},
	# ── 新增：鞋印本身的尺寸，以及「往返」行踪（承接勘查对象C的六步闭环）──
	{"id":"c209","attribute_tags":["直接物证"],"label":"方头靴印","x":960,"y":250,"w":150,"h":42,
	 "desc":"卷尺与放大镜：方头靴印长11.5英寸、宽4英寸，印痕深约0.8英寸——是现场踩得最深的鞋印。鞋头方钝，后跟外侧磨损明显（久站或负重者的典型磨损图谱）。查知识库·足迹分析：鞋印长11.5英寸对应脚长约10.9英寸（27.8厘米），加上鞋头余量正是成年男子的靴底；印宽4英寸、压痕最深，说明来人体格健壮、体重不轻。","tool":"卷尺",
	 "image":"res://assets/scenes/sc02_path.png","anchor":"c209","relation_tags":["H2-06","H2-07"]},
	{"id":"c210","attribute_tags":["直接物证"],"label":"尖头漆皮靴印","x":1200,"y":380,"w":150,"h":42,
	 "desc":"卷尺与放大镜：尖头漆皮靴印长11英寸、宽3.5英寸，印痕深仅约0.5英寸——明显比那双方头靴浅。鞋型窄长、鞋头尖细、后跟细窄，漆皮表面光洁，是体面人士的正装靴。查知识库·足迹分析与步长身高：鞋印长11英寸对应脚长约10.4英寸（26.4厘米），鞋印窄长、落脚又浅，说明此人是个体态清瘦的中等身材成年男子，身高约5英尺8英寸（172厘米）。","tool":"卷尺",
	 "image":"res://assets/scenes/sc02_path.png","anchor":"c210","relation_tags":["H2-09"]},
	{"id":"c211","attribute_tags":["直接物证"],"label":"两串脚印的往返","x":960,"y":480,"w":150,"h":42,
	 "desc":"沿两串脚印一路追踪过去：方头靴那串是双趟——从花园小径进去，又从门口折返出来，有进有出；尖头漆皮靴那串只有单趟——进去了，却找不到出来的脚印。两个人是一起进去的，出来的只有一个。没出来的那个，多半还留在那栋房子里。","tool":"放大镜",
	 "image":"res://assets/scenes/sc02_path.png","anchor":"c211","relation_tags":["H2-10"]},
	# ── Q3 困难观察级干扰（巡警脚印）：correct=false，简单剔除、普通30%、困难70%概率出现 ──
	{"id":"c208","attribute_tags":["直接物证"],"label":"规整的靴印","x":540,"y":470,"w":150,"h":42,
	 "desc":"通道上还有一组规整的靴印，鞋头圆钝、步幅均匀——这是巡警来回勘查时留下的，案发之后才踩上去的。它与两位来客的大步方头靴、小步漆皮靴都不是一回事。","tool":"none",
	 "image":"res://assets/scenes/sc02_path.png","anchor":"c208","relation_tags":[],"correct":false,"silent":true},
]

const STAGE_STREET := "street"
const STAGE_PATH := "path"

var _street_obs: ClueObserver
var _path_obs: ClueObserver
var _stage: String = STAGE_STREET

# ===== 框架配置 =====
func scene_id() -> String: return "scene2"
func clue_source() -> String: return "garden"
func hotspots() -> Array: return STREET_HOTSPOTS + PATH_HOTSPOTS
func scene_title() -> String: return "劳瑞斯顿花园街 3号"
func scene_time_text() -> String: return "DAY 1 上午11:15"
@export var procedural_bg: bool = false

func use_procedural_background() -> bool: return procedural_bg
func wants_atmosphere() -> bool: return false

func scene_background() -> Texture2D: return load("res://assets/scenes/sc_02_garden.png")  # Tier1: 1920x1080 高清（原 sc02_street 1024x576 模糊）

# ===== 阶段 / 进度判断 =====
func _is_terminal_phase(p: int) -> bool:
	return p == Phase.TRANSITION

func _phase_name(p: int) -> String:
	match p:
		Phase.ARRIVAL: return "抵达案发现场"
		Phase.DETECTIVE_DIALOGUE: return "现场引导"
		Phase.OBSERVE: return "花园勘查"
		Phase.REASONING: return "推理验证"
		Phase.TRANSITION: return "过渡"
		_: return "未知阶段"

func _in_observe_phase() -> bool: return _phase == Phase.OBSERVE
func _in_reasoning_phase() -> bool: return _phase == Phase.REASONING
func _in_dialogue_phase() -> bool:
	return _phase == Phase.ARRIVAL or _phase == Phase.DETECTIVE_DIALOGUE or _phase == Phase.TRANSITION

# ===== 观察 / 动作文案 =====
func _observe_locked_msg() -> String: return "请先完成现场引导"
func _observe_open_msg() -> String: return "🔍 观察模式 — 点击花园中的标记点进行勘查"
func _magnifier_msg() -> String: return "🔍 放大镜就绪 — 仔细检查现场痕迹"

func _hotspot_tip(tool: String) -> String:
	if tool == "卷尺": return "\n\n[📏 使用卷尺精确测量 — 场景二解锁工具]"
	return ""

func _npc_talk_text(gc: int) -> String:
	match gc:
		0,1: return "福尔摩斯指向路边：\"看那里——草地被压过了。两道平行的印子，你觉得是什么？\""
		2,3: return "福尔摩斯：\"用卷尺量量前后车轮印之间的纵向距离——那叫轴距（左右两轮的横向间距叫轮距，两者别混淆）。想知道是什么马车？去知识库查查伦敦马车的类型。\""
		4: return "福尔摩斯：\"看看地上——马的蹄印。用放大镜仔细看每个蹄印，蹄铁的磨损程度一样吗？再看蹄印的走向，是直直的还是乱的？\""
		5,6: return "福尔摩斯：\"看看这些脚印——仔细数，有几种不同的？用卷尺量量鞋印的长宽，再量步长（一左一右两个印之间的距离）——一个人的步长和他的身高有关系。\""
		7,8: return "福尔摩斯：\"沿着这两串脚印一路看过去，注意方向——哪一串进去又出来了，哪一串进去了却没再出来？\""
		_: return "福尔摩斯：\"外面能看的差不多了。把线索摆上推理墙，串起来。\""

func _no_evidence_msg() -> String: return "尚未发现任何证据。请先勘查街道与花园。"
func _journal_empty_hint() -> String: return "去勘查现场痕迹"

# ===== 双阶段观察器：街道勘查(c201-204) → 花园通道勘查(c205-206, c209-211) =====
func _create_observers() -> void:
	_stage = STAGE_STREET
	_street_obs = _make_place_observer("street_observer", STREET_HOTSPOTS)
	_path_obs = _make_place_observer("path_observer", PATH_HOTSPOTS)
	if DifficultyManager and DifficultyManager.auto_reveal_clues and STREET_HOTSPOTS.size() > 0:
		_street_obs.show()

func _make_place_observer(oname: String, list: Array) -> ClueObserver:
	var o := ClueObserver.new()
	o.name = oname
	add_child(o)
	var filtered: Array = list
	if DifficultyManager:
		filtered = DifficultyManager.filter_hotspots_by_difficulty(filtered)
	o.setup(self, _obs_text_lbl, _obs_speaker_lbl, filtered, null, null, "",
		_ui.get_world_layer() if _ui else null, _ui.get_world_offset() if _ui else Vector2.ZERO)
	o.hotspot_clicked.connect(_on_hotspot_seen)
	o.clue_recorded.connect(_on_clue_recorded)
	o.all_recorded.connect(_on_all_done)
	return o

func _current_observer() -> ClueObserver:
	return _street_obs if _stage == STAGE_STREET else _path_obs

func _begin_observe(target_noun: String) -> void:
	_stage = STAGE_STREET
	_ui.set_scene_background(load("res://assets/scenes/sc02_street.png"))
	_current_observer().show()
	_ui.set_dialogue("提示", _observe_hint(target_noun) + _observe_warn_suffix() + "\n左侧 LOOK 可重新激活标记；收集完全部线索后打开推理墙整理。")

func _advance_blocked(is_mouse: bool) -> bool:
	if _wall_instance and is_instance_valid(_wall_instance): return true
	if _modal_panel and is_instance_valid(_modal_panel): return true
	if _toolbar and _toolbar.has_method("_is_overlay_active") and _toolbar._is_overlay_active(): return true
	var cur := _current_observer()
	if cur and cur.has_method("is_active") and cur.is_active() and _in_observe_phase(): return true
	return false

func _observe_hint(_noun: String, _person: bool = false) -> String:
	if _stage == STAGE_STREET:
		return "🔍 街道勘查 — " + ("所有可观察点已高亮，点击街道草地与路面上的车辙、马蹄印圆圈" if (DifficultyManager and DifficultyManager.auto_reveal_clues) else "点击街道草地与路面上的车辙、马蹄印标记点")
	return "🔍 花园通道勘查 — " + ("所有可观察点已高亮，点击通道上的脚印与行踪圆圈" if (DifficultyManager and DifficultyManager.auto_reveal_clues) else "点击通道上的脚印尺寸与行踪标记点")

func _street_owned_ids() -> Array:
	var r: Array = []
	for h in STREET_HOTSPOTS: r.append(h["id"])
	return r

func _path_owned_ids() -> Array:
	var r: Array = []
	for h in PATH_HOTSPOTS: r.append(h["id"])
	return r

func _on_all_done(_clues_arr: Array) -> void:
	var cur := _current_observer()
	if cur and cur.has_method("hide"): cur.hide()
	if _stage == STAGE_STREET:
		await _street_to_path_transition()
	else:
		_on_observe_complete()

## 街道勘查完成 → 房屋外墙转场（图2）：福尔摩斯「由远及近」推镜演出（方案A）──
## 远全景(reset_camera, zoom=1.0) → 推近房屋(focus_world_point 1.7) → 门廊特写(2.6)，
## 三段旁白对应「街对面看 → 走近几步 → 到门廊下」；演出期间锁相机输入避免与推镜打架；
## 结束 reset_camera 回统览再切图3，保证花园通道热点坐标对齐。
func _street_to_path_transition() -> void:
	_ui.set_scene_background(load("res://assets/scenes/sc02_facade.png"))
	_ui.set_camera_enabled(false)            # 演出期间锁住玩家拖拽/滚轮，避免与推镜打架
	_ui.reset_camera()                        # 远：全景 zoom=1.0
	# 原著方法论（《四签名》）：勘查开场先立规矩——未掌握证据前不许先下结论
	_ui.set_dialogue("福尔摩斯", "（站在街对面）在掌握全部证据之前就提出理论，是最大的错误——它会让你的判断偏离事实。所以，先看，先记，先量。", "哲理")
	await get_tree().create_timer(1.8).timeout
	_ui.set_dialogue("福尔摩斯", "（站在街对面）劳瑞斯顿花园街三号……先从远处看个全貌。", "从容")
	await get_tree().create_timer(0.45).timeout   # 让镜头先稳到全景（远）
	_ui.focus_world_point(Vector2(960, 540), 1.7)   # 中：走近几步，推近房屋
	_ui.set_dialogue("福尔摩斯", "（走近几步）外墙很干净——没有撬锁、没有破窗。凶手是被人请进来的，或者自己有钥匙。", "思考")
	await get_tree().create_timer(1.7).timeout
	_ui.focus_world_point(Vector2(960, 640), 2.6)   # 近：到门廊下，推近细节
	_ui.set_dialogue("福尔摩斯", "（到门廊下）但门廊下的泥地……留下了我们感兴趣的东西。先记着，屋里才是重头戏。", "从容")
	await get_tree().create_timer(1.7).timeout
	_ui.reset_camera()                        # 回统览，避免镜头偏移导致图3热点错位
	_ui.set_camera_enabled(true)
	_stage = STAGE_PATH
	_ui.set_scene_background(load("res://assets/scenes/sc02_path.png"))
	_current_observer().show()
	_ui.set_dialogue("提示", "街道痕迹已记录。雨后的花园通道还藏着脚步的秘密——注意两串脚印的长度、步长与行踪。")

# ===== 全部线索收集完成 =====
func _on_observe_complete() -> void:
	_ui.set_dialogue("华生", "福尔摩斯，花园里的痕迹全都记录好了——轴距6英尺10英寸的车轮印、右前蹄的新蹄铁、两串并肩的脚印（方头靴11.5英寸、尖头漆皮靴11英寸），还有一进一出与只进不出的行踪……证据很充足。", "思考")
	await get_tree().create_timer(2.5).timeout
	_enter_reasoning()

# ===== 推理假设 =====
func reasoning_hypothesis() -> Dictionary:
	return {
		"title": "案发当晚的交通与人员（推理战场 M1）",
		"description": "一辆伦敦出租马车停在花园街3号门口；泥地里有两组脚印——一高一矮，高个穿方头靴，两人并肩而行。\n\n推理层级（台词库§18）：场景二只作观察事实与浅层推论，「马车夫是凶手」为假设级结论，不作定论。\n\n活跃假设：\n· H2-01 来车是出租四轮马车（轴距6英尺10英寸）\n· H2-02 右前蹄铁新换——马被特别关照\n· H2-03 马曾无人看管——赶车人不在车上\n· H2-04 案发当晚有两个人来过（一高一矮）\n· H2-05 其中一人身高约6英尺（范围估计）\n· H2-06 高个子穿方头靴\n· H2-07 高个子体格强壮（弱-中·可选）\n· H2-08 两人并肩同行抵达（相距很近）\n· H2-09 尖头漆皮靴者体态清瘦（身高约5英尺8英寸）\n· H2-10 方头靴者离开、尖头靴者留在屋内\n\n矛盾标记：\n· C2-01 两组不同脚印（方头靴 vs 尖头漆皮靴）\n· C2-02 乘马车来 vs 泥地大步走\n· C2-03 新蹄铁一只 vs 三只旧蹄铁\n· C2-04 方头靴印双趟（有进有出）vs 尖头靴印单趟（只进无出）",
		"battlefield": {
		"hypotheses": [
			{"id":"H2-01","text":"来车是一辆出租四轮马车","kind":"true","correct":true,"dir":"affirm","subject":["出租马车","马车"],"object":["轴距","6英尺10英寸","82英寸","6.8英尺"],
			 "gate_clue_ids":["c201","c202"],
				 "adopt_desc":"轴距6英尺10英寸（82英寸）符合留存实车实测的出租四轮马车（brougham型）典型轴距；私家大型马车约8英尺6英寸、公共马车更长。轴距越短转弯半径越小，出租马车才能在伦敦小巷里穿行调头——私家大型马车不会这么短。",
				 "new_clue_hint":"知识库·伦敦马车类型：出租四轮马车（brougham型）轴距约6英尺10英寸；私家大型马车约8英尺6英寸。"},
			{"id":"H2-02","text":"右前蹄铁是新换的——这匹马最近被特别关照过","kind":"true","correct":true,"dir":"affirm","subject":["马","蹄铁"],"object":["右前蹄","新换"],
			 "gate_clue_ids":["c203"],
				 "adopt_desc":"右前蹄铁无磨损、边缘锐利，与其余三只磨损状态差异显著；正常使用的马四个蹄铁磨损应大致均匀。",
				 "new_clue_hint":"知识库·马蹄铁与马车：单个蹄铁特别新，说明该蹄铁最近更换过。"},
			{"id":"H2-03","text":"马曾无人看管——赶车的人不在车上","kind":"true","correct":true,"dir":"affirm","subject":["马","赶车人"],"object":["蹄印零乱","无人看管"],
			 "gate_clue_ids":["c204"],
				 "adopt_desc":"蹄印方向散乱、有迂回和停顿痕迹，非正常行进路线。如果有人驾驭，马不会走得这么乱——赶车的不在车上。",
				 "new_clue_hint":"知识库·马蹄铁与马车：马蹄印迹分布零乱（非直线行走），说明马曾无人驾驭。"},
			{"id":"H2-04","text":"案发当晚有两个人来过（一高一矮）","kind":"true","correct":true,"dir":"affirm","subject":["来客"],"object":["两个人","步长"],
			 "gate_clue_ids":["c205","c206"],
				 "adopt_desc":"泥地里有两组明显不同的脚印，彼此挨得很近、部分叠压且都在警察脚印之下——夜间来客共两人，都比警察的脚印早。方头靴那串长11.5英寸、步长约2.6~2.9英尺；尖头漆皮靴那串长11英寸、步长约2.4~2.7英尺。",
				 "new_clue_hint":""},
			{"id":"H2-05","text":"其中一人身高约6英尺（范围估计）","kind":"true","correct":true,"dir":"affirm","subject":["高个子"],"object":["身高","6英尺"],
			 "gate_clue_ids":["c206"],
				 "adopt_desc":"方头靴那串步长2.6~2.9英尺（中值2.75），按步长/身高比0.45推算，身高约6英尺（183cm）；鞋印长11.5英寸、宽4英寸、压痕最深，也符合成年男子的靴底。",
				 "new_clue_hint":"知识库·步长与身高：成人步长约为身高的0.45倍（贝蒂荣）；步幅（同脚相邻两印）约为步长的两倍，两者别混用。"},
			{"id":"H2-06","text":"高个子穿方头靴（体力活的穿法）","kind":"true","correct":true,"dir":"affirm","subject":["高个子"],"object":["方头靴","靴"],
			 "gate_clue_ids":["c205"],
				 "adopt_desc":"大步脚印的鞋头呈方形，非尖头皮靴，与方头靴特征吻合——穿这种靴子的多半是干体力活的。",
				 "new_clue_hint":"放大镜观察脚印形状：大步是方头靴，小步是漆皮靴。"},
			{"id":"H2-07","text":"高个子体格强壮","kind":"true","correct":true,"pool":"manual","dir":"affirm","subject":["高个子"],"object":["体格强壮","强壮"],
			 "gate_clue_ids":["c206"],
				 "adopt_desc":"步幅跨度与印痕深度显示来者体格强壮，属可选强化推断。",
				 "new_clue_hint":""},
			{"id":"H2-08","text":"两个来客是并肩同行抵达的（相距很近）","kind":"true","correct":true,"dir":"affirm","subject":["来客"],"object":["并肩","同行"],
			 "gate_clue_ids":["c205"],
				 "adopt_desc":"方头靴与尖头漆皮靴两串脚印始终挨得很近、并排向前，叠压有先后但方向一致——两人是同时到场、并肩走进去的，而非一前一后各自前来。",
				 "new_clue_hint":""},
			{"id":"H2-09","text":"穿尖头漆皮靴的是个体态清瘦的人（身高约5英尺8英寸）","kind":"true","correct":true,"dir":"affirm","subject":["另一来客"],"object":["身高","5英尺8英寸","清瘦"],
			 "gate_clue_ids":["c210","c206"],
				 "adopt_desc":"尖头漆皮靴那串步长2.4~2.7英尺（中值2.55）→身高约5英尺8英寸（172cm）；鞋印长11英寸、宽3.5英寸、印深约0.5英寸，明显比方头靴窄而浅——鞋型窄长、落脚轻，是个体态清瘦的体面人士，比高个子矮半头。",
				 "new_clue_hint":"知识库·步长与身高：鞋印窄长、压痕浅都与体态清瘦相符；脚长≈身高×0.15，鞋印长还要加上鞋头余量。"},
			{"id":"H2-10","text":"方头靴者离开、尖头靴者留在了屋内","kind":"true","correct":true,"dir":"affirm","subject":["来客"],"object":["双趟","单趟","留在屋内"],
			 "gate_clue_ids":["c211"],
				 "adopt_desc":"追踪两串脚印：方头靴那串是双趟（进去又折返出来，有进有出），尖头漆皮靴那串只有单趟（只进无出）。两人一同进去，出来的只有一个——没出来的那个仍在屋内。此为假设级结论，待室内证据验证。",
				 "new_clue_hint":"知识库·足迹分析：循连续足迹追踪可判断「来去路线、是否折返、是否携物」。"},
			{"id":"H2-M1","text":"来的是身材矮小的报童","kind":"mislead","correct":false,
			 "gate_clue_ids":["c205"],
			 "reject_desc":"报童小步与方头靴大码脚印矛盾：现场主要脚印是方头靴，尺寸与报童不合。",
			 "adopt_desc":""},
			{"id":"H2-M2","text":"来客徒步踏泥大步进入花园","kind":"mislead","correct":false,
			 "gate_clue_ids":["c202"],
			 "reject_desc":"若徒步进入，泥地应留有连续大步足迹；已见并行车轮印与碾轧花草，与乘马车抵达矛盾。",
			 "adopt_desc":""}
		],
		"contradictions": [
			{"id":"C2-01","text":"现场出现两组不同脚印（方头靴 vs 尖头漆皮靴）","correct":true},
			{"id":"C2-02","text":"乘马车来 vs 泥地大步走进入花园","correct":true},
			{"id":"C2-03","text":"一只马蹄铁是新的、其余三只是旧的","correct":true},
			{"id":"C2-04","text":"方头靴印双趟（有进有出）vs 尖头靴印单趟（只进无出）","correct":true}
		],
		"conclusions": [
			{"id":"CL2-1","text":"来的是一辆出租马车","kind":"true","dir":"affirm","subject":["出租马车"],"object":["轴距","6英尺10英寸","82英寸","6.8英尺"],"gate_hypo_ids":["H2-01"],
			 "adopt_desc":"三链之一：轴距6英尺10英寸符合留存实车实测的伦敦出租四轮马车（brougham型）——私家大型马车约8英尺6英寸，不会这么短。"},
			{"id":"CL2-2","text":"这匹马最近被特别关照过（右前蹄铁新换）","kind":"true","dir":"affirm","subject":["马"],"object":["右前蹄铁","新换"],"gate_hypo_ids":["H2-02"],
			 "adopt_desc":"三链之二：右前蹄铁是新的，其余三只磨损——这匹马最近被人特别关照过。"},
			{"id":"CL2-3","text":"赶车的人不在车上——他下了车","kind":"true","dir":"affirm","subject":["赶车人"],"object":["蹄印零乱","下车"],"gate_hypo_ids":["H2-03"],
			 "adopt_desc":"三链之三：马蹄印零乱无章，不是直线行进——赶车的人不在车上，他下了车。"},
			{"id":"CL2-4","text":"马车夫进了那栋空房子（三线合一·假设级）","kind":"true","dir":"affirm","subject":["马车夫"],"object":["空房子"],"gate_hypo_ids":["H2-01","H2-02","H2-03"],"target":"person:KILLER",
			 "adopt_desc":"一辆出租马车、一匹刚换过蹄铁的马、一个不在车上的车夫——他进了那栋空房子。此为假设级结论，待室内证据验证。"},
			{"id":"CL2-5","text":"夜间来客共两人，一高一矮","kind":"true","dir":"affirm","subject":["来客"],"object":["两个人","一高一矮"],"gate_hypo_ids":["H2-04"],
				 "adopt_desc":"两串脚印挨得极近、叠压在警察脚印之下——两个来客，一个步长2.6~2.9英尺，一个2.4~2.7英尺。"},
			{"id":"CL2-6","text":"高个子身高约6英尺、穿方头靴","kind":"true","dir":"affirm","subject":["高个子"],"object":["6英尺","方头靴"],"gate_hypo_ids":["H2-05","H2-06"],"target":"person:KILLER",
				 "adopt_desc":"步长2.6~2.9英尺推算身高约6英尺，鞋印长11.5英寸、宽4英寸、压痕最深；方头靴是体力活的穿法——高个子体貌的关键观察结论（范围估计，不作定论）。"},
			{"id":"CL2-7","text":"两个来客并肩同行、同乘一辆车抵达","kind":"true","dir":"affirm","subject":["来客"],"object":["并肩","同乘"],
			 "gate_hypo_ids":["H2-04","H2-08"],
				 "adopt_desc":"两组脚印挨得极近、并排向前——两人同时到场；结合门口那串出租马车的车辙，他们是同乘那一辆车来的。"},
			{"id":"CL2-8","text":"另一位来客是身高约5英尺8英寸的清瘦个子","kind":"true","dir":"affirm","subject":["另一来客"],"object":["5英尺8英寸","清瘦"],
			 "gate_hypo_ids":["H2-09"],
				 "adopt_desc":"尖头漆皮靴那串步长2.4~2.7英尺、印长11英寸、印深0.5英寸——身高约5英尺8英寸，体态清瘦、穿着体面。"},
			{"id":"CL2-9","text":"两人同入、一人独出——没出来的那个仍在屋内","kind":"true","dir":"affirm","subject":["来客"],"object":["双趟","单趟","屋内"],
			 "gate_hypo_ids":["H2-10"],
				 "adopt_desc":"方头靴双趟有进有出、尖头靴单趟只进无出：走出来的只有一个。留在屋里的那个，极可能就是室内那具尸体——此为假设级结论，待室内证据验证。"},
			{"id":"CL2-M1","text":"来客是身材矮小的少年","kind":"mislead","dir":"affirm","subject":["来客"],"object":["矮小","少年"],"gate_hypo_ids":["H2-M1"],
			 "reject_desc":"小步漆皮靴与方头靴主组矛盾：来客并非矮小少年。"},
			{"id":"CL2-1M","text":"来客徒步踏泥大步进入花园","kind":"mislead","dir":"affirm","subject":["来客"],"object":["徒步","泥地","大步"],"gate_hypo_ids":["H2-M2"],
			 "reject_desc":"并行车轮印与碾轧花草说明来客是乘马车抵达，非徒步大步进入。"},
			{"id":"CL2-2M","text":"来客身材矮小、体格瘦弱","kind":"mislead","dir":"affirm","subject":["来客"],"object":["矮小","瘦弱"],"gate_hypo_ids":["H2-05"],
				 "reject_desc":"现场方头靴步长（2.6~2.9英尺→身高6英尺）、印宽4英寸、压痕最深，均指向高大强壮者，与矮小瘦弱矛盾。"},
			{"id":"CL2-3M","text":"高个子穿小步漆皮靴","kind":"mislead","dir":"affirm","subject":["高个子"],"object":["漆皮靴","小步"],"gate_hypo_ids":["H2-06"],
			 "reject_desc":"大步脚印为方头靴，小步漆皮靴属另一位来客，两者不是同一人。"}
		],
		"milestones": [
			{"id":"S2-1","text":"死亡地点：劳瑞斯顿花园街3号","gate":["c201"]},
			{"id":"S2-2","text":"来的是一辆出租马车（轴距6英尺10英寸）","gate":["H2-01","CL2-1"]},
			{"id":"S2-3","text":"右前蹄铁新换——马被特别关照过","gate":["H2-02","CL2-2"]},
			{"id":"S2-4","text":"蹄印零乱——赶车人不在车上，下了车","gate":["H2-03","CL2-3"]},
			{"id":"S2-5","text":"三线合一：马车夫进了那栋空房子（假设级）","gate":["CL2-4"]},
			{"id":"S2-6","text":"夜间来客两人：一高一矮，高个穿方头靴","gate":["H2-04","CL2-5"]},
			{"id":"S2-7","text":"方头靴印11.5×4英寸、步长2.6~2.9英尺：身高约6英尺的壮汉","gate":["H2-05","H2-07","CL2-6"]},
			{"id":"S2-8","text":"尖头靴印单趟只进无出——他留在了屋里","gate":["H2-10"]},
		],
	},
	"chain_id": scene_id(),
	"expected_clues": STREET_HOTSPOTS.size() + PATH_HOTSPOTS.size(),
	"insight_bonus": 0
}

# ===== 面板内容 =====
func map_locations() -> Array:
	return [
		{"t":"贝克街221B", "d":"福尔摩斯寓所 — 场景一"},
		{"t":"劳瑞斯顿花园街3号·室外", "d":"案发现场 — 当前场景"},
		{"t":"花园街3号·室内", "d":"尸体现场 — 待进入场景三"},
	]

func casebook_steps() -> Array:
	return ["抵达案发现场", "听取现场引导", "勘查花园痕迹", "推理墙验证"]

func casebook_done_flags() -> Array:
	return [_phase >= Phase.DETECTIVE_DIALOGUE, _phase >= Phase.OBSERVE, _clues.size() >= STREET_HOTSPOTS.size() + PATH_HOTSPOTS.size(), _phase >= Phase.REASONING]

func inventory_items() -> Array:
	return ["🔍 放大镜（初始）", "📏 卷尺（场景二解锁）", "🧪 化学试剂盒"]

func settings_lines() -> Array:
	return [
		"难度：" + ["简单", "普通", "困难"][_difficulty] + " — 选定场景后不可更改",
		"操作：点击观察→放大查看→记录线索→推理墙→评价",
		"📏 卷尺：场景二起可用，测量轴距/鞋印尺寸/步长等物理证据",
		"💡 本案马车轴距≈6英尺10英寸（出租四轮马车 brougham 型；私家大型马车约8英尺6英寸）",
		"音效：MVP 阶段暂无（M3 补全）",
	]

# ===== 对话阶段（节点由基类 _make_nodes / _start_dialogue 驱动） =====
func _enter_arrival() -> void:
	# 对齐 08 稿 v3.16.0 §场景二阶段0到达现场（L615-631）
	_start_dialogue(_make_nodes([
		["a0","系统","（演出）马车缓缓停在劳瑞斯顿花园街三号门口。雨景，灰蒙蒙的天空，街道两旁是破旧的联排房屋。","","guide"],
		["a1","福尔摩斯","（推开车门，看向街道）我们到了。劳瑞斯顿花园街三号——案发现场。","","从容"],
		["a2","华生","（皱眉）这地方……可不怎么体面。","","思考"],
		["a3","福尔摩斯","先别急着进去。在进入现场之前，先看看门外——室内的东西会被人挪动，室外的痕迹不会撒谎，尤其是一夜的雨之后。","","指导"],
		["a4","系统","【场景目标】勘查花园外围，对凶手特征做出范围估计\n可探索区域：花园小径、路边草地、人行道\n可使用工具：卷尺、放大镜","","guide"]]), "a0", _on_arrival_ended)

func _on_arrival_ended() -> void:
	_show_detective_dialogue()

func _show_detective_dialogue() -> void:
	_phase = Phase.DETECTIVE_DIALOGUE
	# 对齐 08 稿 v3.16.0 场景二：本阶段改为 福尔摩斯+华生 现场引导
	#（移除原 b0-b5 葛莱森/雷斯垂德对话——按"场景二只留福尔摩斯+华生"对齐要求）。
	_start_dialogue(_make_nodes([
		["b0","福尔摩斯","华生，站住。别急着进屋——苏格兰场的人已经在里面了，他们只会把现场越弄越乱。","","从容"],
		["b1","华生","（环顾四周）那我们……就在外面看？","","思考"],
		["b2","福尔摩斯","对。雨后的泥地是最好的记录者：车轮印、马蹄印、还有脚印。室外的痕迹，比屋里任何东西都诚实。","","指导"],
		["b3","华生","（点头）我明白了——从痕迹反推：什么车、什么人、几个人。","","思考"],
		["b4","福尔摩斯","（拍了拍你的肩）聪明。去吧，把每一条都看仔细。证据不会自己跳出来。","","自信"],
	]), "b0", _on_detective_ended)

func _on_detective_ended() -> void:
	_phase = Phase.OBSERVE
	_begin_observe("花园")

func _enter_reasoning() -> void:
	_phase = Phase.REASONING; _wall_auto = true
	_prompt_think("福尔摩斯", "华生，证据齐全了。把这些线索摆上推理墙——什么车、什么人、几号人，在案发那晚进过这座花园。", "自信")

func _enter_transition() -> void:
	_phase = Phase.TRANSITION
	# 对齐 08 稿 v3.16.0 场景二「阶段末：场景小结与进入室内」（L1173-1198）+ Q4 条件化教学时刻：
	#   简单 = 完整教学（逐条讲解第一/二/三线索 + 「三条线指向同一个人」哲理）
	#   普通 = 标准总结（原 c0-c8）
	#   困难 = 精简（仅总结 + 谜题钩子，去掉教学长段与过渡闲笔）
	var diff := DifficultyManager.Difficulty.NORMAL
	if DifficultyManager: diff = DifficultyManager.current_difficulty
	var nodes: Array[Resource] = []
	if diff == DifficultyManager.Difficulty.EASY:
		nodes = _make_nodes([
			["c0","福尔摩斯","（直起身，拍掉手上的泥）好了，外面能看的差不多了。","ct","从容"],
			["ct","福尔摩斯","他们乘出租马车来的；马车的右前蹄铁是新换的；赶车的不在车上——他进了那栋房子。两个人，一个高个子，一个矮一些。","ca","自信"],
			["ca","福尔摩斯","（突然转向玩家，教学时刻的口吻）等一下。在我们进去之前——我希望你把刚才收集的三条证据，亲手连成一条链。","cb","指导"],
			["cb","福尔摩斯","第一——车轮印的轴距6英尺10英寸，符合伦敦出租四轮马车（brougham型）。私家大型马车要8英尺6英寸，不会这么短，因为它们不钻小巷。→ 来的是一辆出租马车。","cc","指导"],
			["cc","福尔摩斯","第二——右前蹄铁是新的，其他三个磨损。正常使用的马，四个蹄铁磨损应大致均匀。→ 这匹马最近被特别关照过——很可能就是来过案发现场。","cd","指导"],
			["cd","福尔摩斯","第三——马蹄印零乱无章，不是直线行进。一匹正常工作的马不会这样。→ 赶车的人不在车上。他下了车。","ce","指导"],
			["ce","福尔摩斯","把这三条串起来——一辆出租马车、一匹刚换过蹄铁的马、一个不在车上的车夫。他进了那栋空房子。","cf","自信"],
			["cf","福尔摩斯","以后遇到案子，先问自己：'有几条线在指向同一个方向？'一条线可能是巧合，两条线可能是偶然，三条线指向同一个人——就是答案。","c2","哲理"],
			["c2","华生","那我们……进去吗？","c3","思考"],
			["c3","福尔摩斯","（看向空屋的门）当然。真正的好戏在里面。","c4","从容"],
			["c4","华生","（皱眉，低声）等等——马车夫进了屋……但他是一个人吗？死者为什么会跟他进去？","c5","疑惑"],
		["c5","福尔摩斯","（嘴角微微上扬）好问题。警察在屋里了，葛莱森警长和雷斯垂德警长——两位正在为我们争取时间。我们进去看看就知道了。","c8","狡黠"],
		["c8","system","（谜题钩子）马蹄印显示：一个新蹄铁，三个旧蹄铁——全城那么多出租马车，怎么找到这一匹？此问题已记入推理战场待验证。","","guide"],
		])
	elif diff == DifficultyManager.Difficulty.HARD:
		nodes = _make_nodes([
			["c0","福尔摩斯","（直起身）外面收完了。","c1","从容"],
			["c1","福尔摩斯","出租马车、新蹄铁、不在车上的车夫——两人进过花园。剩下的，屋里见。","c4","自信"],
			["c4","华生","等等——马车夫进了屋……但他是一个人吗？","c5","疑惑"],
			["c5","福尔摩斯","（嘴角微扬）好问题。警察在屋里了，葛莱森警长和雷斯垂德警长——两位正在为我们争取时间。进去。","c8","狡黠"],
			["c8","system","（谜题钩子）一个新蹄铁，三个旧蹄铁——全城那么多出租马车，怎么找到这一匹？此问题已记入推理战场待验证。","","guide"],
		])
	else:
		nodes = _make_nodes([
			["c0","福尔摩斯","（直起身，拍掉手上的泥）好了，外面能看的差不多了。","c1","从容"],
			["c1","福尔摩斯","他们乘出租马车来的；马车的右前蹄铁是新换的；赶车的不在车上——他进了那栋房子。两个人，一个高个子，一个矮一些。","c2","自信"],
			["c2","华生","那我们……进去吗？","c3","思考"],
			["c3","福尔摩斯","（看向空屋的门）当然。真正的好戏在里面。","c4","从容"],
			["c4","华生","（皱眉，低声）等等——马车夫进了屋……但他是一个人吗？死者为什么会跟他进去？","c5","疑惑"],
		["c5","福尔摩斯","（嘴角微微上扬）好问题。警察在屋里了，葛莱森警长和雷斯垂德警长——两位正在为我们争取时间。我们进去看看就知道了。","c8","狡黠"],
		["c8","system","（谜题钩子）马蹄印显示：一个新蹄铁，三个旧蹄铁——全城那么多出租马车，怎么找到这一匹？此问题已记入推理战场待验证。","","guide"],
		])
	_start_dialogue(nodes, "c0", _go_to_next_scene)

func _go_to_next_scene() -> void:
	# 过渡对话结束后弹出「侦破过程」评价面板（风格对齐场景一），点继续再存档进入下一场景
	_show_scene_rating("场景二 完成 · 侦破过程", "res://scenes/scene3.tscn", Callable(self, "_save_and_transition").bind("scene2", "res://scenes/scene3.tscn"))

# ===== 读档分支（ClueSystem 同步与通知已由基类 _restore_saved_state 完成） =====
# 关键修复（2026-09-16 思傅报 bug）：读档后线索收集提示圆圈重新出现、且可二次收集。
# 根因：ClueObserver 每次读档都被重新创建、_recorded_ids 为空；仅 OBSERVE 分支经 restore_observer
# 恢复，REASONING/TRANSITION/ARRIVAL/DETECTIVE_DIALOGUE 分支完全不恢复；且简单模式
# _create_observers 会 auto_reveal 直接 show() 画出全部（含已收集）圆圈；mark_recorded 此前只隐藏
# 按钮、不删已绘圆圈 → 已收集线索圆圈残留，退出推理墙后可见、且可点击二次收集。
# 修复：进入任意分支前，先统一恢复两套观察器的「已收集」状态并隐藏全部观察器；
# OBSERVE 未集齐分支再按需 show() 对应观察器（restore_observer 内部会 show）。
func _apply_restored_phase(p: int, ids: Array, _clues_arr: Array) -> bool:
	_phase = p
	# 统一恢复两套观察器「已收集」状态（删掉已收集线索的提示圆圈），并隐藏全部观察器，
	# 杜绝读档后已收集线索仍显示圆圈且可被点击二次收集。
	_restore_observers_from_ids(ids)
	_hide_observers()
	match p:
		Phase.ARRIVAL:
			_enter_arrival(); return true
		Phase.DETECTIVE_DIALOGUE:
			_show_detective_dialogue(); return true
		Phase.OBSERVE:
			_phase = Phase.OBSERVE
			var total := STREET_HOTSPOTS.size() + PATH_HOTSPOTS.size()
			if _clues.size() >= total:
				# 死局防御：线索已集齐但阶段还停在勘查——all_recorded 不会再触发
				_enter_reasoning(); return true
			# 按已收集数决定恢复在哪一子阶段：<4 → 街道勘查；≥4（街道已集齐）→ 花园通道勘查
			if _clues.size() >= STREET_HOTSPOTS.size():
				_stage = STAGE_PATH
				_ui.set_scene_background(load("res://assets/scenes/sc02_path.png"))
				_ui.restore_observer(_path_obs, ids, _path_owned_ids())
				_ui.set_dialogue("提示", "已恢复进度 — 花园通道勘查阶段（已收集 " + str(_clues.size()) + "/" + str(total) + " 条）")
			else:
				_stage = STAGE_STREET
				_ui.set_scene_background(load("res://assets/scenes/sc02_street.png"))
				_ui.restore_observer(_street_obs, ids, _street_owned_ids())
				_ui.set_dialogue("提示", "已恢复进度 — 街道勘查阶段（已收集 " + str(_clues.size()) + "/" + str(total) + " 条）")
			return true
		Phase.REASONING:
			_phase = Phase.REASONING; _wall_auto = true; _open_wall(); return true
		Phase.TRANSITION:
			# 终局（已过场）读档：重放「阶段末过场对话」后展示「侦破过程」结束面板，
			# 而非直接跳到评价页。否则在过场对话中存档（验证后推进 1-2 步）读档会跳过该对话——用户报的跳流程 bug。
			# 重放后对话结束自动 _go_to_next_scene → _show_scene_rating（同正常流程）。
			_enter_transition()
			return true
	return false

## 恢复两套观察器的「已收集」状态（读档用）：对每条已保存线索调用对应观察器的 mark_recorded，
## 标记已收集、隐藏命中按钮、并静默删除其提示圆圈（mark_recorded 内部处理）。
func _restore_observers_from_ids(ids: Array) -> void:
	for obs in [_street_obs, _path_obs]:
		if obs == null: continue
		for cid in ids:
			obs.mark_recorded(cid)

## 隐藏两套观察器（读档默认隐藏；仅 OBSERVE 未集齐分支按需 show）。
func _hide_observers() -> void:
	for obs in [_street_obs, _path_obs]:
		if obs != null and obs.has_method("hide"): obs.hide()

# ===== Q2 推理墙四档回应（覆盖基类 _default_wall_verify）=====
# 验证后按整体 verdict 播放场景二专属四档回应（对齐 08 稿场景二 Step6 + 阶段末教学），
# 播完再按 advance 推进过渡（REASONING 阶段 / 线索收满）或回观察（预览墙）。
# 机制与场景一 _show_*_verdict_dialogue 一致：墙只调 on_verify(verdict)，推进由本回调内部负责。
# stars 为墙透传的三维星（基类 _open_wall 现已透传），本场景未使用但需保持签名兼容。
# ============== 长期 L1 · 真相节点驱动剧情 · 场景二试点 ==============
# 3 个试点节点：H2-01（凶手个子高）/ CL2-1（凶手穿漆皮方头靴）/ C2-01（德雷伯之死）
# 每建立一个真相节点，福尔摩斯插一句即时评论 — 玩家在墙内操作时就能感受到反馈，
# 而不是等退出墙、等结算才知道自己推得对不对。
var _l1_truth_comments: Dictionary = {
	"H2-01": {"speaker": "福尔摩斯", "text": "步长二英尺半——一个高个子。你抓着了。", "expr": "认可"},
	"H2-04": {"type": "inject", "nodes": [
		{"id": "l1_h204a", "speaker": "福尔摩斯", "text": "（盯着推理墙，低声）两人——一个高个子穿靴子，一个矮个子漆皮靴。", "mood": "凝思"},
		{"id": "l1_h204b", "speaker": "福尔摩斯", "text": "一个踩点，一个动手。分工明确，不是临时起意。", "mood": "坚定"},
	]},
	"CL2-1": {"speaker": "福尔摩斯", "text": "漆皮方头靴，不是平民穿的——凶手有点身份。", "expr": "凝思"},
	"CL2-2": {"speaker": "华生", "text": "他是坐马车来的——这我倒是没想到。", "expr": "惊讶"},
	"CL2-5": {"speaker": "福尔摩斯", "text": "来客两人，一高一矮——身材差得远。", "expr": "凝思"},
	"CL2-6": {"speaker": "福尔摩斯", "text": "矮个穿漆皮靴——记住这个特征。", "expr": "坚定"},
}
var _l1_comments_shown: Dictionary = {}

func _on_wall_created(wall: ReasoningWall) -> void:
	wall.truth_node_discovered.connect(_on_truth_node_discovered)

func _on_truth_node_discovered(node_id: String, node_kind: String, chain_id: String) -> void:
	if _l1_comments_shown.has(node_id):
		return
	if not _l1_truth_comments.has(node_id):
		return
	var info: Dictionary = _l1_truth_comments[node_id]
	_l1_comments_shown[node_id] = true
	var evtype: String = str(info.get("type", "notification"))
	match evtype:
		"inject":
			# 对话注入：下一段 _start_dialogue 时自动 prepend 到开头
			var inject_nodes: Array = info.get("nodes", [])
			_l1_queue_inject(inject_nodes)
		"notification":
			var speaker: String = info.get("speaker", "")
			var txt: String = info.get("text", "")
			if _ui and _ui.has_method("show_notification"):
				_ui.show_notification(speaker + "：" + txt)

func _default_wall_verify(verdict: int, stars: Dictionary = {}) -> void:
	var fb = {
		0: ["错误 ❌", Color(0.95, 0.3, 0.3)],
		1: ["存疑 ❓", Color(0.95, 0.8, 0.2)],
		2: ["正确 ✅", Color(0.4, 0.85, 0.4)],
		3: ["正确 🌟", Color(0.3, 0.95, 0.3)],
	}
	var entry = fb.get(verdict, ["等待", Color.WHITE])
	_ui.show_notification("推理验证结果：" + entry[0])
	# 推进判定与基类一致：仅 REASONING 阶段或线索已收满才推进；OBSERVE 阶段提前开墙属预览，不推进。
	var advance := _in_reasoning_phase() or (_clues.size() >= hotspots().size())
	_show_scene2_verdict_dialogue(verdict, advance)

func _show_scene2_verdict_dialogue(v: int, advance: bool) -> void:
	if _ui: _ui.set_camera_enabled(false)   # 验证回应：禁用摄像机
	var diff := DifficultyManager.Difficulty.NORMAL
	if DifficultyManager: diff = DifficultyManager.current_difficulty
	var nodes: Array[Resource] = []
	match v:
		3:  # VERIFIED —— 总结式四档，对齐「三条线指向同一个人」
			nodes.append(_mk_node("v1","福尔摩斯","（点头）不错。三条不同方向的线索，同时指向同一个人——这就是回溯推理。","click",["v2"],[],"认可"))
			if diff == DifficultyManager.Difficulty.EASY:
				nodes.append(_mk_node("v2","福尔摩斯","第一——车轮印轴距6英尺10英寸，符合伦敦出租四轮马车（私家大型马车要8英尺6英寸）；第二——右前蹄铁是新的，这匹马最近被特别关照过；第三——马蹄印零乱，赶车的人不在车上，他下了车。","click",["v3"],[],"指导"))
				nodes.append(_mk_node("v3","福尔摩斯","把这三条串起来：一辆出租马车、一匹刚换过蹄铁的马、一个不在车上的车夫——他进了那栋空房子。记住：一条线可能是巧合，两条线可能是偶然，三条线指向同一个人，就是答案。","click",["v4"],[],"哲理"))
				nodes.append(_mk_node("v4","华生","（在小本子上记）三条线——同一个方向——就是答案……","click",["end"],[],"思考"))
			else:
				nodes.append(_mk_node("v2","华生","（在小本子上记）三条线指向同一个人……","click",["end"],[],"思考"))
		2:  # SUPPORTED
			nodes.append(_mk_node("v1","福尔摩斯","方向对了，但你的链子有一环只是'可能'。进去之后，室内的证据会替你补上。","click",["end"],[],"从容"))
		1:  # INSUFFICIENT
			nodes.append(_mk_node("v1","福尔摩斯","你下的结论，跑得比证据快了。先回去把轴距、蹄铁、脚印重新看一遍。","click",["end"],[],"从容"))
		_:  # CONTRADICTORY(0)
			nodes.append(_mk_node("v1","福尔摩斯","你的链子自己打架了。马车、蹄铁、脚印指向的不是一个人。推翻重来。","click",["v1b"],[],"从容"))
			# Phase 4.3：误导旁支变体——按玩家实际采纳的误导项给"此路不通"引导（不阻断推进）
			var adopted2: Array = _reasoning_signal("scene2").get("adopted_misleads", [])
			if adopted2.has("H2-M1"):
				nodes.append(_mk_node("v1b","华生","（翻笔记）你之前提到'报童'——报童是小步快跑，现场可是方头靴大步印，两回事。","click",["v1c"],[],"疑惑"))
				nodes.append(_mk_node("v1c","福尔摩斯","回推理墙，把'报童'那条标成反对。排除一条错路，比猜对一条近路更值钱。","click",["end"],[],"凝思"))
			elif adopted2.has("H2-M2"):
				nodes.append(_mk_node("v1b","华生","（翻笔记）你之前说'徒步踏泥大步进花园'——可车轮印一路碾到门口，他是坐车来的。","click",["v1c"],[],"疑惑"))
				nodes.append(_mk_node("v1c","福尔摩斯","回推理墙，把'徒步踏泥'标成反对。排除一条错路，比猜对一条近路更值钱。","click",["end"],[],"凝思"))
			else:
				nodes.append(_mk_node("v1b","福尔摩斯","回推理墙，把站不住的说法一条条标成反对——排除错路，剩下就是真相。","click",["end"],[],"凝思"))
	if nodes.is_empty():
		nodes.append(_mk_node("v1","福尔摩斯","（看着推理墙）再想想。","click",["end"],[],"从容"))
	# 软性回报：推理质量高 → 福尔摩斯主动提示下一段注意事项
	var sig2: Dictionary = _reasoning_signal("scene2")
	var ratio2: float = sig2.get("display_ratio", 0.0)
	var quality2: String = "low"
	if ratio2 >= 0.7:
		quality2 = "high"
	elif ratio2 >= 0.4:
		quality2 = "mid"
	match quality2:
		"high":
			# 替换原 end 前置入一段洞察
			var bonus2 := _mk_node("vq","福尔摩斯","（指着地面）进去之后注意三样东西——地毯上的血迹形状、壁炉边的烟灰、窗台上的刮痕。你推到这一步，下一步就该知道看哪儿了。","click",["end"],[],"凝思")
			for i in range(nodes.size()):
				var nd = nodes[i]
				if nd.id == "end":
					continue
				if "end" in nd.next:
					nd.next = bonus2.next.duplicate()
					bonus2.next = ["end"]
					nodes.insert(i + 1, bonus2)
					break
		"low":
			if nodes.size() > 0 and nodes[-1].id != "end":
				var last2 := nodes[-1]
				var hint2 := _mk_node("vq_low","华生","（皱着眉）我还是觉得哪里不对……","click",["vq_low2"],[],"疑惑")
				var hint2b := _mk_node("vq_low2","福尔摩斯","别急。把现场的每样东西按顺序重新摆一遍——先到的是谁，后到的是谁，谁先离开，谁留下了。","click",["end"],[],"从容")
				last2.next = ["vq_low"]
				nodes.append(hint2)
				nodes.append(hint2b)
	_start_dialogue(nodes, "v1", _on_scene2_verdict_end.bind(advance))

func _on_scene2_verdict_end(advance: bool) -> void:
	if _ui: _ui.set_camera_enabled(true)
	if advance:
		_advance_now()
	else:
		# 预览墙（OBSERVE 阶段提前开墙提交）：不推进，回到观察继续收集线索
		_ui.reset_camera()
		_current_observer().show()
		_ui.set_dialogue("提示", "推理墙预览结束，继续收集线索。")
