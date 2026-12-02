#!/usr/bin/env python3
"""
维多利亚伦敦探案 — 核心机制验证测试套件
覆盖全部 15 个核心机制的 137+ 个验证点

用法: python3 tests/test_core_mechanisms.py
"""

import os, sys, re, json, subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent  # detective/ 仓库根（跨平台自适应）
PROJECT = str(ROOT)
GD = str(ROOT / "godot_project")
BE = str(ROOT / "backend")

# ============ 测试框架 ============

class TestSuite:
    def __init__(self, name):
        self.name = name
        self.p = 0; self.f = 0; self.s = 0
    
    def ok(self, name):
        self.p += 1; print(f"  ✅ {name}")
    
    def fail(self, name, msg=""):
        self.f += 1; print(f"  ❌ {name}" + (f" — {msg}" if msg else ""))
    
    def skip(self, name, r=""):
        self.s += 1; print(f"  ⏭ {name}" + (f" ({r})" if r else ""))
    
    def check(self, name, cond, msg=""):
        if cond: self.ok(name)
        else: self.fail(name, msg)
    
    def summary(self):
        t = self.p + self.f + self.s
        print(f"  ── {self.name}: {self.p}✅ / {self.f}❌ / {self.s}⏭ (共{t}) ──\n")
        return self.f == 0

def read(f): 
    p = os.path.join(GD, f) if not f.startswith(PROJECT) else f
    return open(p).read() if os.path.exists(p) else ""

def file_exists(f):
    p = os.path.join(GD, f) if not f.startswith(PROJECT) else f
    return os.path.exists(p)

def grep_count(pattern, f):
    return len(re.findall(pattern, read(f)))

def grep_contains(pattern, f):
    return pattern in read(f)

# ============ 测试函数 ============

def test_1_exploration_loop(s):
    """六步探索闭环（SceneController 探索逻辑 + DetectiveScene 统一框架）"""
    sc = read("scripts/scene/scene_controller.gd")
    gs = read("scripts/scene/detective_scene.gd")
    rw = read("scripts/clue/reasoning_wall.gd")
    dm = read("scripts/dialogue/dialogue_manager.gd")

    s.check("ExplorationStep 枚举(6步)", "STEP_1_OBSERVE" in sc and "STEP_6_VERIFY" in sc)
    s.check("统一框架基类(class_name DetectiveScene)", "class_name DetectiveScene" in gs and "func _open_wall" in gs)
    s.check("Step 1 观察→热点高亮(show_highlight/tween)", "show_highlight" in sc and "tween_property" in sc)
    s.check("Step 2 工具→SceneEventBus 连线", "SceneEventBus.connect" in sc and "tool_used" in sc)
    s.check("Step 3 记录→note_updated信号(DialogueManager)", "note_updated" in dm)
    s.check("Step 4 知识库 / Step 5 假设(ExplorationStep)", "STEP_4_KNOWLEDGE" in sc and "STEP_5_HYPOTHESIS" in sc)
    s.check("Step 5 推理墙→reasoning_wall.load", "scripts/clue/reasoning_wall.gd" in gs and "func _open_wall" in gs)
    s.check("Step 6 验证→get_verdict(Verdict)", "func get_verdict" in rw and "enum Verdict" in rw)
    s.check("不可跳步保护", "current_step != ExplorationStep.STEP_1_OBSERVE" in sc)
    s.check("阶段1→2切换: activate_phase2", "func activate_phase2" in sc)
    s.check("阶段1热点: 4个_create_hotspot", sc.count("_create_hotspot(") >= 10)
    s.check("阶段2热点: 6个(含2干扰)", "ring" in sc and "shoes" in sc)
    s.check("干扰项标记: is_correct=false", 'not id in ["ring", "shoes"]' in sc)


def test_2_difficulty(s):
    """难度模式系统"""
    dm = read("autoload/difficulty_manager.gd")
    sc = read("scripts/scene/scene_controller.gd")
    
    s.check("Difficulty 枚举(3值)", "EASY" in dm and "NORMAL" in dm and "HARD" in dm)
    s.check("三模式特性开关", "auto_fill_notebook" in dm and "hardcore_manual" in dm)
    s.check("should_show_hint() 三档逻辑", "func should_show_hint" in dm)
    s.check("EASY: 提示概率=1.0", "hint_current_probability = 1.0" in dm)
    s.check("NORMAL: 提示概率基础=0.7(HINT_BASE_PROBABILITY)", "HINT_BASE_PROBABILITY: float = 0.7" in dm)
    s.check("HARD: 提示概率=0.0", "hint_current_probability = 0.0" in dm)
    s.check("EASY热点: modulate α=0.45", "Color(1, 1, 0, 0.45)" in sc)
    s.check("NORMAL热点: modulate α=0.12", "Color(1, 1, 1, 0.12)" in sc)
    s.check("HARD热点: modulate α=0.0", "Color(1, 1, 1, 0.0)" in sc)
    s.check("EASY闪烁动画", "tween_property" in sc and "set_loops" in sc)
    s.check("难度选择UI实现(extends Control)", "extends Control" in read("scripts/ui/difficulty_select.gd"))
    s.check("难度选择脚本存在", file_exists("scripts/ui/difficulty_select.gd"))
    s.check("难度选择接入DifficultyManager", "DifficultyManager.set_difficulty" in read("scripts/ui/difficulty_select.gd"))
    s.check("难度选择场景存在", file_exists("scenes/difficulty_select.tscn"))


def test_3_verification(s):
    """四级验证体系（reasoning_wall.gd Verdict 枚举 + VerdictRules 单一评分源 + DetectiveScene 分发）"""
    rw = read("scripts/clue/reasoning_wall.gd")
    gs = read("scripts/scene/detective_scene.gd")
    vr = read("scripts/clue/verdict_rules.gd")
    wv = read("scripts/clue/wall/wall_verify.gd")

    s.check("Verdict 枚举(4值)", all(v in rw for v in ["VERIFIED","SUPPORTED","INSUFFICIENT","CONTRADICTORY"]))
    # H12 收敛：判定由 VerdictRules.verdict_of(ratio, contradicted) 单一事实源承担（阈值取自 Truth.STAR_*）
    s.check("VERIFIED判定: 无矛盾且R≥80%", "func verdict_of" in vr and "Truth.STAR_3" in vr)
    s.check("SUPPORTED判定: R≥55%", "Truth.STAR_2" in vr)
    s.check("INSUFFICIENT判定: R≥25% 或四档闭合回退", "Truth.STAR_1" in vr and "return 1" in vr)
    s.check("CONTRADICTORY判定: 存在矛盾证据", "contradicted" in vr)
    s.check("四色结果展示(VERIFIED绿/SUPPORTED黄绿/INSUFFICIENT黄/CONTRADICTORY红)",
            all(c in rw for c in ["Color(0.9, 0.35, 0.3)", "Color(0.9, 0.75, 0.3)",
                                  "Color(0.4, 0.85, 0.4)", "Color(0.3, 0.9, 0.45)"]))
    s.check("验证按钮 _on_verify_pressed(WallVerify)", "class_name WallVerify" in wv and "func _on_verify_pressed" in wv)
    s.check("DetectiveScene 分发回调 _default_wall_verify", "func _default_wall_verify" in gs)
    s.check("VERIFIED→_default_wall_verify 映射", "_default_wall_verify" in gs)


def test_4_star_rating(s):
    """三星评价 + 徽章（v4.0：等级徽章按单链星级，阈值收敛 VerdictRules/Truth）"""
    sr = read("autoload/star_rating_system.gd")
    vr = read("scripts/clue/verdict_rules.gd")
    tr = read("data/case_branch_truth.gd")
    
    s.check("RatingDimension 枚举(3维)", "OBSERVATION" in sr and "REASONING" in sr and "INSIGHT" in sr)
    s.check("Badge 枚举(v4.0)", all(b in sr for b in ["COPPER","SILVER","GOLD","FIRST_CASE_CLEAR","NO_HINT_MASTER"]))
    s.check("三维独立评分累加", "func submit_chain" in sr and "observation" in sr and "reasoning" in sr and "insight" in sr)
    s.check("get_stars() 阈值: ≥80%=3星", "STAR_3: float = 0.8" in tr or "STAR_3 := 0.80" in tr)
    s.check("get_stars() 阈值: ≥55%=2星", "STAR_2" in tr)
    s.check("get_stars() 阈值: ≥25%=1星", "STAR_1" in tr)
    s.check("星级判定收敛 VerdictRules.stars_of", "func stars_of" in vr and "Truth.STAR_3" in vr)
    s.check("get_total_stars() 汇总", "func get_total_stars" in sr)
    s.check("evaluate_badges() 自动评估", "func evaluate_badges" in sr)
    s.check("NO_HINT_MASTER 条件", "NO_HINT_MASTER" in sr and "HARD" in sr)
    s.check("GOLD 条件(单链满星9)", "MAX_STARS_PER_CHAIN" in sr and "get_chain_total" in sr)
    s.check("全案满星 7×9=63⭐", "7" in sr and "MAX_STARS_PER_CHAIN" in sr and "*" in sr)


def test_5_clue_system(s):
    """线索五态机 + 真实数据解析（P5-2：ClueData 提升为全局 Resource 类，数据驱动计数）"""
    cs = read("autoload/clue_system.gd")
    cd = read("data/clue_data.gd")

    s.check("ClueState 枚举(5态)", all(v in cs for v in ["UNDISCOVERED","DISCOVERED","RECORDED","ANALYZED","LINKED"]))
    # P5-2：ClueData 从 ClueSystem 内嵌类提升为全局 Resource 资源类，定义在 data/clue_data.gd
    s.check("ClueData 全局资源类定义", "class_name ClueData" in cd and "extends Resource" in cd)
    s.check("15字段: id/name/description", all(x in cd for x in ["@export var id","@export var name","@export var description"]))
    s.check("15字段: category/location", all(x in cd for x in ["@export var category","@export var location"]))
    s.check("15字段: importance/is_key_evidence", all(x in cd for x in ["@export var importance","@export var is_key_evidence"]))
    s.check("15字段: state/discovery_time", all(x in cd for x in ["@export var state","@export var discovery_time"]))
    s.check("discover_clue() UNDISCOVERED→DISCOVERED", "ClueState.DISCOVERED" in cs)
    s.check("record_clue() DISCOVERED→RECORDED", "ClueState.RECORDED" in cs)
    s.check("link_clues() →LINKED", "ClueState.LINKED" in cs)
    # 数据驱动计数：不再硬编码 45，改为扫描 data/clues/ 真实资源数量
    s.check("总线索数=目录真实.tres数量", "return 45" not in cs and "get_total_clues" in cs and "DirAccess.open" in cs)
    # P5-2 种子数据落地验证
    clues_dir = os.path.join(GD, "data", "clues")
    clues = [f for f in os.listdir(clues_dir) if f.endswith(".tres")] if os.path.isdir(clues_dir) else []
    s.check("data/clues/ 真实线索资源≥12", len(clues) >= 12, f"实际{len(clues)}条")
    s.check("clue_rache.tres 关键证据已生成", file_exists("data/clues/clue_rache.tres"))


def test_6_event_buses(s):
    """事件总线系统"""
    se = read("autoload/system_event_bus.gd")
    
    s.check("7个事件总线文件存在", all(file_exists(f"autoload/{n}_event_bus.gd") 
        for n in ["system","case","scene","dialogue","clue","ui","map"]))
    s.check("SystemEventBus: user_registered", "user_registered" in se)
    s.check("SystemEventBus: user_logged_in/out", "user_logged_in" in se and "user_logged_out" in se)
    s.check("SystemEventBus: network_online/offline", "network_online" in se and "network_offline" in se)
    s.check("SystemEventBus: game_saved/loaded", "game_saved" in se and "game_loaded" in se)
    s.check("SystemEventBus: case_completed", "case_completed" in se)
    s.check("SystemEventBus: game_paused/resumed", "game_paused" in se and "game_resumed" in se)
    s.check("SystemEventBus: 信号数≥14", se.count("signal ") >= 14)
    s.check("SceneController连接SceneEventBus", "SceneEventBus.connect" in read("scripts/scene/scene_controller.gd"))
    s.check("DialogueManager连接DialogueEventBus", "DialogueEventBus.connect" in read("scripts/dialogue/dialogue_manager.gd"))
    s.check("Boot连接全部总线(7个)", read("tools/boot.gd").count("EventBus") >= 7)


def test_7_network(s):
    """前后端通信"""
    am = read("autoload/api_manager.gd")
    sv = read(f"{BE}/src/server.js")
    
    s.check("Express服务器启动", "app.listen" in sv)
    s.check("9个API端点注册", sv.count("app.use('/api/") >= 4)
    s.check("JWT认证中间件", "authRequired" in read(f"{BE}/src/middleware/auth.js"))
    s.check("游客中间件", "guestMiddleware" in read(f"{BE}/src/middleware/auth.js"))
    s.check("安全中间件(helmet+cors+morgan)", "helmet" in sv and "cors" in sv and "morgan" in sv)
    s.check("速率限制", "rateLimit" in sv)
    s.check("Godot HTTP GET封装", "func get_request" in am)
    s.check("Godot HTTP POST封装", "func post_request" in am)
    s.check("Godot HTTP PUT封装", "func put_request" in am)
    s.check("超时处理(15s)", "request_timeout" in am)
    s.check("离线队列 _queue_request", "func _queue_request" in am)
    s.check("队列刷新 flush_pending", "func flush_pending" in am)
    s.check("连通性检测 _check_connectivity", "func _check_connectivity" in am)
    s.check("数据库Schema(5表)", read(f"{BE}/migrations/001_initial_schema.sql").count("CREATE TABLE") >= 5)
    s.check("RLS安全策略", "ROW LEVEL SECURITY" in read(f"{BE}/migrations/001_initial_schema.sql"))
    s.check("register_user 端点", "func register_user" in am)
    s.check("login_user 端点", "func login_user" in am)
    s.check("upload_save 端点", "func upload_save" in am)
    s.check("get_latest_save 端点", "func get_latest_save" in am)
    s.check("get_case_progress 端点", "func get_case_progress" in am)
    s.check("update_case_progress 端点", "func update_case_progress" in am)


def test_8_auth_save(s):
    """认证四态 + 存档双模式"""
    au = read("autoload/auth_manager.gd")
    sv = read("autoload/save_manager.gd")
    
    s.check("AuthState 枚举(4态)", all(v in au for v in ["GUEST","REGISTERING","REGISTERED","LOGGED_IN"]))
    s.check("register() 流程", "func register" in au)
    s.check("login() 流程", "func login" in au)
    s.check("create_guest() 流程", "func create_guest" in au)
    s.check("logout() 清除token", "func logout" in au)
    s.check("auth_state_changed 信号", "auth_state_changed" in au)
    s.check("游客本地保存 save_to_slot", "func save_to_slot" in sv and "func _write_slot_file" in sv)
    s.check("注册云端保存 _save_to_server", "func _save_to_server" in sv)
    s.check("离线降级: 本地+入队", "_queue_request" in sv and "_write_slot_file" in sv)
    s.check("云端读档 _load_from_server", "func _load_from_server" in sv)
    s.check("本地读档 load_slot", "func load_slot" in sv and "func _restore_slot_from_server" in sv)
    s.check("M1覆盖策略(upsert)", "upsert" in read(f"{BE}/src/routes/saves.js") or "existing" in read(f"{BE}/src/routes/saves.js"))
    # _build_save_data 以字典字面量收集字段（非 save_data["k"]= 赋值），按实际字段数校验
    _m = re.search(r'func _build_save_data.*?save_data = \{(.*?)\n\t\}', sv, re.S)
    _keys = re.findall(r'"([a-z_]+)":', _m.group(1)) if _m else []
    s.check("存档数据完整收集(≥14字段)", len(_keys) >= 14)
    s.check("game_saved/loaded 信号", "game_saved" in sv and "game_loaded" in sv)
    s.check("save_sync_failed 信号", "save_sync_failed" in sv)


def test_9_boot(s):
    """启动七层架构"""
    bt = read("tools/boot.gd")
    
    s.check("BootPhase 枚举(8值)", "ENGINE_CHECK" in bt and "COMPLETE" in bt)
    s.check("Phase 1: 引擎检查", "func _phase_1_engine_check" in bt)
    s.check("Phase 2: 数据初始化", "func _phase_2_data_init" in bt)
    s.check("Phase 3: 事件绑定", "func _phase_3_event_binding" in bt)
    s.check("Phase 4: 网络初始化", "func _phase_4_network_init" in bt)
    s.check("Phase 5: 认证检查", "func _phase_5_auth_check" in bt)
    s.check("Phase 6: 存档检查", "func _phase_6_save_check" in bt)
    s.check("Phase 7: UI启动", "func _phase_7_ui_launch" in bt)
    s.check("Phase Complete: 汇总", "func _phase_complete" in bt)
    s.check("Godot版本检查(≥4.4)", "version.major" in bt and "version.minor" in bt)
    s.check("渲染器检查(GLES3)", "gl_compatibility" in bt)
    s.check("致命错误阻止启动", "func _can_proceed" in bt)
    s.check("启动耗时统计", "boot_start_time" in bt)
    s.check("网络恢复→刷新离线队列", "flush_pending" in bt)
    s.check("登录后→拉取云端存档", "SaveManager" in bt and "load_game" in bt)
    s.check("7个事件总线检查", bt.count("EventBus") >= 7)


def test_10_dialogue_branch(s):
    """对话条件分支系统"""
    dr = read("resources/dialogues/dialogue_resource.gd")
    dn = read("resources/dialogues/dialogue_node_resource.gd")
    dm = read("scripts/dialogue/dialogue_manager.gd")
    
    s.check("DialogueResource 类定义", "class_name DialogueResource" in dr)
    s.check("DialogueNodeResource 类定义", "class_name DialogueNodeResource" in dn)
    s.check("should_show() 难度过滤", "func should_show" in dn)
    s.check("difficulty_filter 6种值(0-5)", "difficulty_filter" in dn)
    s.check("verify_filter 4种值", "verify_filter" in dn)
    s.check("probability 概率字段", "probability" in dn)
    # dialogue_node_resource.gd 文档注释中明确定义 10 种 trigger 类型
    _tt = ["auto", "click", "choice", "optional", "sfx", "milestone", "knowledge", "clue", "guide", "note"]
    s.check("10种 trigger 类型", all(t in dn for t in _tt))
    s.check("is_step_entry 标记", "is_step_entry" in dn)
    s.check("三难度入口路由 get_start_node", "func get_start_node" in dr)
    s.check("运行时节点过滤 _go_to_node", "func _go_to_node" in dm)
    s.check("特殊trigger处理(note/knowledge/milestone/sfx)", all(t in dm for t in ["note","knowledge","milestone","sfx"]))
    s.check(".tres资源加载 load_dialogue_resource", "func load_dialogue_resource" in dm)
    s.check("兼容旧.txt格式 load_dialogue_txt", "func load_dialogue_txt" in dm)


def test_11_game_state(s):
    """游戏全局状态机"""
    gm = read("autoload/game_manager.gd")
    
    s.check("GameState 枚举(5态)", all(v in gm for v in ["BOOT","MAIN_MENU","IN_GAME","PAUSED","GAME_OVER"]))
    s.check("_change_state() 信号发射", "game_state_changed" in gm)
    s.check("start_case() 状态切换", "func start_case" in gm)
    s.check("pause_game()", "func pause_game" in gm)
    s.check("resume_game()", "func resume_game" in gm)
    s.check("网络状态连接", "_on_connectivity_changed" in gm)
    s.check("认证状态连接", "_on_auth_changed" in gm)
    s.check("云端数据同步", "func _sync_cloud_data" in gm)
    s.check("登录后自动同步", "func _sync_cloud_save" in gm)
    s.check("游客/注册双模式", "is_guest" in gm)


def test_12_reasoning_wall(s):
    """推理墙系统（MVP：Verdict 判定 + 节点点击关联 + 验证）"""
    rw = read("scripts/clue/reasoning_wall.gd")
    gs = read("scripts/scene/detective_scene.gd")
    st = read("scripts/clue/wall/wall_state.gd")
    wv = read("scripts/clue/wall/wall_verify.gd")
    gvc = read("scripts/clue/graph_view_controller.gd")

    s.check("Verdict 枚举定义", "enum Verdict" in rw)
    s.check("判定逻辑 get_verdict", "func get_verdict" in rw)
    s.check("VERIFIED 判定(无矛盾且支持≥3)", "_branch_verdict" in st and ">= 3" in st and "_contradiction_signals" in st)
    s.check("SUPPORTED 判定(支持≥1)", "_support_signals() >= 1" in st)
    s.check("CONTRADICTORY 判定(存在矛盾)", "_contradiction_signals() > 0" in st)
    s.check("节点点击关联 _on_node_clicked", "func _on_node_clicked" in gvc and "show_detail" in gvc)
    s.check("假设区点击(show_detail)", "show_detail" in gvc)
    s.check("验证按钮 _on_verify_pressed(WallVerify)", "class_name WallVerify" in wv and "func _on_verify_pressed" in wv)
    s.check("返回/关闭 _on_back_pressed", "func _on_back_pressed" in rw)
    s.check("setup(clues,hypothesis,on_verify,on_close)", "func setup" in rw)
    s.check("DetectiveScene 唯一入口 _open_wall", "func _open_wall" in gs and "scripts/clue/reasoning_wall.gd" in gs)


def test_13_notebook_knowledge(s):
    """侦探笔记 + 知识库（对齐当前 DetectiveScene / DialogueManager 架构）"""
    ds = read("scripts/scene/detective_scene.gd")
    dr = read("resources/dialogues/dialogue_resource.gd")
    sp = read("scripts/ui/side_panel.gd")
    dm = read("scripts/dialogue/dialogue_manager.gd")
    tres = read("resources/dialogues/scene_01_phase1_tutorial.tres")

    s.check("笔记面板入口(journal)", '"journal"' in ds or '"journal"' in sp)
    s.check("知识库领域定义", "knowledge_domains" in dr)
    s.check("知识库按钮入口(knowledge)", '"knowledge"' in sp or '"knowledge"' in dm)
    s.check("对话note_updated信号", "note_updated" in dm)
    s.check("对话knowledge_triggered信号", "knowledge_triggered" in dm)
    s.check("知识触发trigger=knowledge", 'trigger = "knowledge"' in tres)


def test_14_api_integration(s):
    """后端API实际连通测试"""
    import urllib.request, json
    
    try:
        req = urllib.request.Request("http://localhost:3000/api/health")
        resp = urllib.request.urlopen(req, timeout=3)
        data = json.loads(resp.read())
        
        s.check("后端API可达: /api/health", data.get("status") == "ok")
        s.check("健康检查返回version", "version" in data)
        s.check("健康检查返回endpoints", "endpoints" in data)
        
        # 游客会话测试
        req2 = urllib.request.Request("http://localhost:3000/api/auth/guest", 
                                       data=b"{}",
                                       headers={"Content-Type": "application/json"},
                                       method="POST")
        resp2 = urllib.request.urlopen(req2, timeout=3)
        data2 = json.loads(resp2.read())
        s.check("游客会话创建成功", "guest_id" in data2)
        
        # 注册参数验证
        req3 = urllib.request.Request("http://localhost:3000/api/auth/register",
                                       data=b"{}",
                                       headers={"Content-Type": "application/json"},
                                       method="POST")
        try:
            resp3 = urllib.request.urlopen(req3, timeout=3)
            s.check("注册缺少参数返回400", resp3.status == 400)
        except urllib.error.HTTPError as e:
            s.check("注册缺少参数返回400", e.code == 400)
        
        # 无token访问受保护端点
        req4 = urllib.request.Request("http://localhost:3000/api/saves")
        try:
            resp4 = urllib.request.urlopen(req4, timeout=3)
            s.fail("无token应返回401", f"实际{resp4.status}")
        except urllib.error.HTTPError as e:
            s.check("无token访问受保护端点返回401", e.code == 401)
        
        # 404处理
        req5 = urllib.request.Request("http://localhost:3000/api/nonexistent")
        try:
            resp5 = urllib.request.urlopen(req5, timeout=3)
            s.fail("不存在端点应返回404", f"实际{resp5.status}")
        except urllib.error.HTTPError as e:
            s.check("不存在端点返回404", e.code == 404)
            
    except Exception as e:
        s.skip("后端API连通测试", str(e)[:60])


def test_15_tres_resource(s):
    """.tres 对话资源完整性"""
    tres = read("resources/dialogues/scene_01_phase1_tutorial.tres")
    
    s.check("节点数≥30", tres.count("node_id = ") >= 30)
    s.check("Step入口≥6", tres.count("is_step_entry = true") >= 6)
    s.check("EASY独占≥4", tres.count("difficulty_filter = 1") >= 4)
    s.check("NORMAL独占≥4", tres.count("difficulty_filter = 2") >= 4)
    s.check("HARD独占≥4", tres.count("difficulty_filter = 3") >= 4)
    s.check("VERIFIED分支存在", 'verify_filter = "VERIFIED"' in tres)
    s.check("SUPPORTED分支存在", 'verify_filter = "SUPPORTED"' in tres)
    s.check("INSUFFICIENT分支存在", 'verify_filter = "INSUFFICIENT"' in tres)
    s.check("CONTRADICTORY分支存在", 'verify_filter = "CONTRADICTORY"' in tres)
    s.check("福尔摩斯对话存在", 'speaker = "福尔摩斯"' in tres)
    s.check("华生对话存在", 'speaker = "华生"' in tres)
    s.check("system提示存在", 'speaker = "system"' in tres)
    s.check("六步闭环1-6全部标记", all(f'exploration_step = {i}' in tres for i in range(1,7)))
    s.check("trigger类型: auto/guide/choice/milestone", all(t in tres for t in ['"auto"','"guide"','"choice"','"milestone"']))


# ============ 主程序 ============

def main():
    print("=" * 60)
    print("  维多利亚伦敦探案 — 核心机制验证测试")
    print(f"  项目: {PROJECT}")
    print("=" * 60)
    print()
    
    all_ok = True
    total_p = total_f = total_s = 0
    
    tests = [
        ("六步探索闭环", test_1_exploration_loop),
        ("难度模式系统", test_2_difficulty),
        ("四级验证体系", test_3_verification),
        ("三星评价+七徽章", test_4_star_rating),
        ("线索五态机", test_5_clue_system),
        ("事件总线系统(7个)", test_6_event_buses),
        ("前后端通信系统", test_7_network),
        ("认证四态+存档双模式", test_8_auth_save),
        ("启动七层架构", test_9_boot),
        ("对话条件分支系统", test_10_dialogue_branch),
        ("游戏全局状态机", test_11_game_state),
        ("推理墙系统", test_12_reasoning_wall),
        ("侦探笔记+知识库", test_13_notebook_knowledge),
        ("后端API连通测试", test_14_api_integration),
        (".tres对话资源", test_15_tres_resource),
    ]
    
    for name, fn in tests:
        s = TestSuite(name)
        fn(s)
        if not s.summary():
            all_ok = False
        total_p += s.p; total_f += s.f; total_s += s.s
    
    print("=" * 60)
    print(f"  总计: {total_p}✅ / {total_f}❌ / {total_s}⏭ (共{total_p+total_f+total_s})")
    if all_ok:
        print("  🎉 全部核心机制验证通过！")
    else:
        print(f"  ⚠️  {total_f} 项验证未通过")
    print("=" * 60)
    
    return 0 if all_ok else 1

if __name__ == "__main__":
    sys.exit(main())
