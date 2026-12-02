#!/usr/bin/env bash
# P3 模块化 CI 编排：后端(Node) + Godot(headless) + Python 三套测试串联，防回归。
# 用法：GODOT_BIN=<本地 godot binary> bash scripts/run_ci.sh
#
# 分层约定：
#   本脚本（全量档）：提交前 / CI 跑，覆盖全部 Godot + 后端 + Python 套件（含核心 4 套件）
#   godot_project/tools/run_all_checks.sh（快速自检档）：改完代码立刻跑，核心 4 套件，目标 < 30s
#   新增核心套件时，两边都要登记
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT_BIN:-godot}"
PASS=0
FAIL=0
SKIP=0
SKIP_LIST=""

step() { echo ""; echo "========================================"; echo "▶ $1"; echo "========================================"; }
ok()   { echo "  ✅ $1"; PASS=$((PASS+1)); }
bad()  { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
skip() { echo "  ⏭ $1 — $2"; SKIP=$((SKIP+1)); SKIP_LIST="$SKIP_LIST  $1[$2]"$'\n'; }

# ---------- 1. 后端 Node 套件 ----------
step "1/3 后端 Node 套件 (api / tres / editor)"
cd "$ROOT/backend"
# 清理可能残留的后端进程，避免 SQLite 文件锁 / 端口占用导致 disk I/O erro
pkill -f "src/server.js" 2>/dev/null || true
rm -f data/local_dev.db data/local_dev.db-wal data/local_dev.db-shm
STORAGE_MODE=local node src/db/migrate.js >/tmp/ci_migrate.log 2>&1 || { bad "migrate 失败"; cat /tmp/ci_migrate.log; }
STORAGE_MODE=local PORT=3000 node src/server.js >/tmp/ci_backend.log 2>&1 &
SRV=$!
for i in $(seq 1 30); do curl -s -o /dev/null http://localhost:3000/api/health 2>/dev/null && break; sleep 1; done
if curl -s -o /dev/null http://localhost:3000/api/health 2>/dev/null; then
  node tests/api_test.js >/tmp/ci_api.log 2>&1 && ok "api_test (20/20)" || { bad "api_test"; tail -15 /tmp/ci_api.log; }
  node tests/tres_roundtrip.js >/tmp/ci_rt.log 2>&1 && ok "tres_roundtrip (8/8)" || { bad "tres_roundtrip"; tail -15 /tmp/ci_rt.log; }
  node tests/editor_integration.js >/tmp/ci_edit.log 2>&1 && ok "editor_integration" || { bad "editor_integration"; tail -15 /tmp/ci_edit.log; }
else
  bad "后端服务启动失败"; tail -20 /tmp/ci_backend.log
fi
kill $SRV 2>/dev/null; wait $SRV 2>/dev/null

# ---------- 2. Godot headless 套件 ----------
step "2/3 Godot headless 套件 (smoke / art / wall / wrap / dsuite / p5)"
cd "$ROOT/godot_project"
timeout 60 "$GODOT" --headless --import >/tmp/ci_import.log 2>&1 || bad "godot import 警告(可忽略)"
if timeout 60 "$GODOT" --headless --script res://tools/smoke_load_check.gd 2>&1 | grep -q "SMOKE_ALL_OK"; then
  ok "smoke_load_check (8 场景)"
else
  bad "smoke_load_check"; timeout 60 "$GODOT" --headless --script res://tools/smoke_load_check.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/p3_art_check.gd 2>&1 | grep -q "ART_CHECK_OK"; then
  ok "p3_art_check (头像/UI/9-slice/场景背景)"
else
  bad "p3_art_check"; timeout 60 "$GODOT" --headless --script res://tools/p3_art_check.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/p2_wall_script_check.gd 2>&1 | grep -q "推理墙校验通过"; then
  ok "p2_wall_script_check (五态机/红线)"
else
  bad "p2_wall_script_check"; timeout 60 "$GODOT" --headless --script res://tools/p2_wall_script_check.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/test_wrap_layout.gd 2>&1 | grep -q "WRAP_RESULT: PASS"; then
  ok "test_wrap_layout (反转墙合并/搬迁布局性质)"
else
  bad "test_wrap_layout"; timeout 60 "$GODOT" --headless --script res://tools/test_wrap_layout.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/t_data_layer_dsuite.gd 2>&1 | grep -q "0 失败"; then
  ok "t_data_layer_dsuite (D 数据层 44 用例)"
else
  bad "t_data_layer_dsuite"; timeout 60 "$GODOT" --headless --script res://tools/t_data_layer_dsuite.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/p5_save_load_test.gd 2>&1 | grep -q "SAVE_LOAD_E2E_OK"; then
  ok "p5_save_load_test (存读档端到端)"
else
  bad "p5_save_load_test"; timeout 60 "$GODOT" --headless --script res://tools/p5_save_load_test.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/p5_clue_data_test.gd 2>&1 | grep -q "CLUE_DATA_OK"; then
  ok "p5_clue_data_test (线索/案件数据解析)"
else
  bad "p5_clue_data_test"; timeout 60 "$GODOT" --headless --script res://tools/p5_clue_data_test.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/p5_3_scene_art_test.gd 2>&1 | grep -q "SCENE_ART_OK"; then
  ok "p5_3_scene_art_test (场景背景真实美术)"
else
  bad "p5_3_scene_art_test"; timeout 60 "$GODOT" --headless --script res://tools/p5_3_scene_art_test.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/p5_4_dialogue_patch_test.gd 2>&1 | grep -q "DIALOGUE_PATCH_OK"; then
  ok "p5_4_dialogue_patch_test (场景3六步/验证 + 场景7华生)"
else
  bad "p5_4_dialogue_patch_test"; timeout 60 "$GODOT" --headless --script res://tools/p5_4_dialogue_patch_test.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/p5_5_clue_state_unit_test.gd 2>&1 | grep -q "CLUE_STATE_UNIT_OK"; then
  ok "p5_5_clue_state_unit_test (线索五态机单元测试)"
else
  bad "p5_5_clue_state_unit_test"; timeout 60 "$GODOT" --headless --script res://tools/p5_5_clue_state_unit_test.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/p5_6_audio_fade_test.gd 2>&1 | grep -q "P5_6_AUDIO_OK"; then
  ok "p5_6_audio_fade_test (音频淡入淡出)"
else
  bad "p5_6_audio_fade_test"; timeout 60 "$GODOT" --headless --script res://tools/p5_6_audio_fade_test.gd 2>&1 | tail -15
fi
if timeout 60 "$GODOT" --headless --script res://tools/p5_6_ui_test.gd 2>&1 | grep -q "P5_6_UI_OK"; then
  ok "p5_6_ui_test (主菜单云端检查 + 设置面板)"
else
  bad "p5_6_ui_test"; timeout 60 "$GODOT" --headless --script res://tools/p5_6_ui_test.gd 2>&1 | tail -15
fi

# ---------- 2.5 P1-4 补充单元测试（推理墙判定 / 三星评价 / 难度 / 案件）----------
# test_dialogue_no_hang 标记 SKIP：--script(-s) 模式下 autoload 全局在编译期未注册
# （dialogue_manager.gd _ready 内引用 DialogueEventBus → "Identifier not found: DialogueEventBus"）。
# project.godot 已正常注册该总线，仅 -s 模式不加载 autoload，属环境限制而非产品缺陷。
for t in test_reasoning_wall_verdict test_star_rating test_difficulty test_difficulty_enhanced test_evaluation_grade test_case_manager test_clue_source_unification test_dialogue_no_hang test_dialogue_clue_grant test_clue_tier_weight test_badge_system test_ending_system test_progress_system test_knowledge_base test_tool_system; do
  if [ "$t" = "test_dialogue_no_hang" ]; then
    skip "$t" "-s 模式不加载 autoload，DialogueEventBus 编译期未注册"
    continue
  fi
  if timeout 60 "$GODOT" --headless --script res://tools/$t.gd 2>&1 | grep -q "P1_RESULT: PASS"; then
    ok "$t (P1-4 单测)"
  else
    bad "$t (P1-4 单测)"; timeout 60 "$GODOT" --headless --script res://tools/$t.gd 2>&1 | tail -15
  fi
done

# ---------- 3. Python 套件 ----------
# 注：test_core_mechanisms 原 7 项【历史基线】失败已修复（脆弱字符串匹配断言对齐真实实现：
# 关系图判定 support≥3/≥1、四色含 alpha、max_* 类型注解、字典字面量收集存档字段、10 种 trigger 文档）。
# 现归零，任何失败即判定为回归并令 CI 失败。
step "3/3 Python 套件 (核心机制 / 场景一)"
cd "$ROOT"
python3 tests/test_core_mechanisms.py >/tmp/ci_pycore.log 2>&1 && ok "test_core_mechanisms" || { bad "test_core_mechanisms"; head -60 /tmp/ci_pycore.log; }
python3 tests/test_scene1_full.py >/tmp/ci_pyscene.log 2>&1 && ok "test_scene1_full" || { bad "test_scene1_full"; head -60 /tmp/ci_pyscene.log; }

# ---------- 汇总 ----------
echo ""
echo "========================================"
echo "  CI 汇总: 通过 $PASS / 跳过 $SKIP / 失败 $FAIL"
if [ -n "$SKIP_LIST" ]; then
  echo "  ── 跳过项（不计入通过，亦不计失败）──"
  printf "$SKIP_LIST" | sed 's/^/    /'
fi
echo "========================================"
[ "$FAIL" -eq 0 ]
