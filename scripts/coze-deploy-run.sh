#!/usr/bin/env bash
set -euo pipefail

# 基于脚本位置定位项目根目录
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

# 显式声明关键环境变量
export PORT=3000

# 数据库持久化：未配 Supabase 时走本地 SQLite，库落到工作区内（沙箱仅快照 /workspace/projects，/root 非持久）
export SQLITE_PATH="$PROJECT_DIR/backend/data/local_dev.db"

# 清理 5000 端口残留进程（绝不碰 9000）
fuser -k 5000/tcp 2>/dev/null || true
sleep 1

# 启动后端 API（后台）
echo "[coze-deploy-run] 启动后端 API 服务 (端口 3000)..."
cd backend
if [ ! -d "node_modules" ]; then
    pnpm install --frozen-lockfile 2>/dev/null || pnpm install
fi
nohup node src/server.js > /tmp/coze-deploy-backend.log 2>&1 &
BACKEND_PID=$!
echo "[coze-deploy-run] 后端 PID: $BACKEND_PID"
sleep 2

# 检查后端是否启动成功
if curl -s http://localhost:3000/api/health > /dev/null 2>&1; then
    echo "[coze-deploy-run] 后端 API 已启动"
else
    echo "[coze-deploy-run] 后端可能未成功启动，检查日志: /tmp/coze-deploy-backend.log"
fi

# 回到项目根目录，启动 Web 原型静态服务（前台）
cd "$PROJECT_DIR"
echo "[coze-deploy-run] 启动 Web 原型服务 (端口 5000)..."

# 用 proxy_server.py 而非裸 http.server：前端会调用 /api/*（注册/登录/游客会话、云端存档），
# 裸 http.server 不做代理 → 部署环境所有 API 请求 404。
# 目录必须是 godot_project/web_build（Godot 导出产物）：正式域名此前服务 web_prototype，
# 那是 7-21 的纯静态教学关原型，只调 /api/auth/*，没有 /api/saves → 线上完全没有存档功能。
exec python3 proxy_server.py --port 5000 --directory godot_project/web_build
