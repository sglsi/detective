#!/usr/bin/env bash
set -euo pipefail

# 基于脚本位置定位项目根目录
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

# 显式声明关键环境变量（可用外部 env 覆盖：PORT=4000 bash scripts/coze-preview-run.sh）
export PORT="${PORT:-3000}"

# SQLITE_PATH 仅 local 模式生效（Supabase 模式下 storage.js 根本不读它，存档走托管库）。
# 未配置 Supabase 时把库落在工作区内：沙箱仅快照 /workspace/projects，/root 非持久。
export SQLITE_PATH="${SQLITE_PATH:-$PROJECT_DIR/backend/data/local_dev.db}"

# 清理 5000 端口残留进程（绝不碰 9000）：fuser 不一定存在，scripts/kill_port.sh 用 ss 兜底
bash "$PROJECT_DIR/scripts/kill_port.sh" 5000
sleep 1

# 启动后端 API（后台）
echo "[coze-preview-run] 启动后端 API 服务 (端口 $PORT)..."
cd backend
if [ ! -d "node_modules" ]; then
    pnpm install
fi
nohup node src/server.js > /tmp/coze-backend.log 2>&1 &
BACKEND_PID=$!
echo "[coze-preview-run] 后端 PID: $BACKEND_PID"
sleep 2

# 检查后端是否启动成功
if curl -s "http://127.0.0.1:$PORT/api/health" > /dev/null 2>&1; then
    echo "[coze-preview-run] 后端 API 已启动"
else
    echo "[coze-preview-run] 后端可能未成功启动，检查日志: /tmp/coze-backend.log"
fi

# 回到项目根目录，启动代理服务器（支持 API 转发）
cd "$PROJECT_DIR"
echo "[coze-preview-run] 启动代理服务器 (端口 5000)..."

# 使用代理服务器，将 /api/* 请求转发到后端（反代目标跟随 PORT）
export BACKEND_URL="${BACKEND_URL:-http://127.0.0.1:$PORT}"
exec python3 proxy_server.py --port 5000 --directory godot_project/web_build
