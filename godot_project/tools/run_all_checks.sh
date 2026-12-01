#!/usr/bin/env bash
# 统一门禁：一条命令跑完 Godot 核心/完整套件并汇总（防测试假绿/死套件）。
# 用法：bash godot_project/tools/run_all_checks.sh [--all]
#   --all  完整档 = 核心 + 摸底确认可用的扩展套件
# 退出码：全绿 0；任一套件 FAIL / TIMEOUT 为 1
#
# 分层约定：
#   本脚本（快速自检档）：改完代码立刻跑，核心 4 套件，目标 < 30s
#   scripts/run_ci.sh（全量档）：提交前 / CI 跑，覆盖全部 Godot + 后端
#   新增核心套件时，两边都要登记
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT_PROJECT="$ROOT/godot_project"
LOCAL_BIN="$GODOT_PROJECT/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64"
if [ -x "$LOCAL_BIN" ]; then
	GODOT="${GODOT_BIN:-$LOCAL_BIN}"
else
	GODOT="${GODOT_BIN:-godot}"
fi
TIMEOUT_SEC=120

# 套件表：脚本名|通过哨兵（grep -E）
CORE=(
	"test_wrap_layout|WRAP_RESULT: PASS"
	"t_data_layer_dsuite|0 失败"
	"test_reasoning_wall_verdict|P1_RESULT: PASS"
	"p2_wall_script_check|推理墙校验通过"
)
EXTRA=(
	"t_x04_cycle_guard|X04 环兜底回归"
	"t_h12_verdict_parity|0 失败"
	"t_l02_layout_suite|L02_SUITE_RESULT: PASS"
	"t_l03_column_suite|L03_RESULT: PASS"
	"t_l_layout_suite|L01_SUITE_RESULT: PASS"
	"t_f_cross_scene_suite|0 失败"
	"t_e_branch_suite|0 失败"
	"smoke_load_check|SMOKE_ALL_OK"
	"t_phase0_verdict_sync|P0_SYNC OK"
)

SUITES=("${CORE[@]}")
[ "${1:-}" = "--all" ] && SUITES+=("${EXTRA[@]}")

pass=0
fail=0
rows=()

for entry in "${SUITES[@]}"; do
	t="${entry%%|*}"
	key="${entry##*|}"
	log="/tmp/gate_${t}.log"
	start=$(date +%s)
	timeout "$TIMEOUT_SEC" "$GODOT" --headless --path "$GODOT_PROJECT" -s "res://tools/${t}.gd" >"$log" 2>&1
	rc=$?
	dur=$(( $(date +%s) - start ))
	if [ "$rc" -eq 124 ]; then
		status="TIMEOUT"
		fail=$((fail+1))
		detail="超过 ${TIMEOUT_SEC}s，日志见 $log"
	elif grep -qE "$key" "$log"; then
		status="PASS"
		pass=$((pass+1))
		detail="$(grep -E "$key" "$log" | head -1 | tr -s ' ' | cut -c1-72)"
	else
		status="FAIL"
		fail=$((fail+1))
		detail="哨兵缺失: $key（日志尾见 $log）"
	fi
	rows+=("$(printf '%-28s %-7s %6ss  %s' "$t" "$status" "$dur" "$detail")")
done

echo ""
printf '%b\n' "=============== Godot 门禁汇总 ==============="
printf '%-28s %-7s %7s  %s\n' "套件" "结果" "耗时" "关键计数"
echo "-----------------------------------------------"
for r in "${rows[@]}"; do echo "$r"; done
echo "-----------------------------------------------"
printf '总计: 通过 %d / 失败 %d\n' "$pass" "$fail"
echo "=============================================="
[ "$fail" -eq 0 ]