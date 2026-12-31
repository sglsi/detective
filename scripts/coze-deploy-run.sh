#!/usr/bin/env bash
set -euo pipefail

# 基于脚本位置定位项目根目录
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

# 显式声明关键环境变量（可用外部 env 覆盖：PORT=4000 bash scripts/coze-deploy-run.sh）
export PORT="${PORT:-3000}"

# SQLITE_PATH 仅 local 模式生效（Supabase 模式下 storage.js 根本不读它，存档走托管库）。
# 未配置 Supabase 时把库落在工作区内：沙箱仅快照 /workspace/projects，/root 非持久。
export SQLITE_PATH="${SQLITE_PATH:-$PROJECT_DIR/backend/data/local_dev.db}"

# 清理 5000 端口残留进程（绝不碰 9000）：fuser 不一定存在，scripts/kill_port.sh 用 ss 兜底
bash "$PROJECT_DIR/scripts/kill_port.sh" 5000
sleep 1

# 启动后端 API（后台）
echo "[coze-deploy-run] 启动后端 API 服务 (端口 $PORT)..."
cd backend
if [ ! -d "node_modules" ]; then
    pnpm install --frozen-lockfile 2>/dev/null || pnpm install
fi
nohup node src/server.js > /tmp/coze-deploy-backend.log 2>&1 &
BACKEND_PID=$!
echo "[coze-deploy-run] 后端 PID: $BACKEND_PID"
sleep 2

# 检查后端是否启动成功
if curl -s "http://127.0.0.1:$PORT/api/health" > /dev/null 2>&1; then
    echo "[coze-deploy-run] 后端 API 已启动"
else
    echo "[coze-deploy-run] 后端可能未成功启动，检查日志: /tmp/coze-deploy-backend.log"
fi

# 回到项目根目录，启动 Web 原型静态服务（前台）
cd "$PROJECT_DIR"
echo "[coze-deploy-run] 启动 Web 原型服务 (端口 5000)..."

# 静态服务 + /api 反代必须走带代理的实现：前端会调用 /api/*（注册/登录/游客会话、云端存档），
# 裸静态服务器不做代理 → 部署环境所有 API 请求 404。
# 目录必须是 godot_project/web_build（Godot 导出产物）：正式域名此前服务 web_prototype，
# 那是 7-21 的纯静态教学关原型，只调 /api/auth/*，没有 /api/saves → 线上完全没有存档功能。
# 反代目标跟随 PORT，避免改了后端端口而代理仍指向 3000。
#
# 用 node 版 web_static_server.js 而不是 python 版 proxy_server.py：
# 平台部署只接受一个运行时（.coze [project].requires = ["nodejs-24"]），
# 声明两个运行时会在 deploy 时直接 E5000 "project.requires only supports one runtime"。
# 两者行为等价（静态文件/MIME//api 反代//kb 路由/入口 302 版本戳），本地预览仍用 python 版。
export BACKEND_URL="${BACKEND_URL:-http://127.0.0.1:$PORT}"
exec node "$PROJECT_DIR/scripts/web_static_server.js" --port 5000 --directory "$PROJECT_DIR/godot_project/web_build"
