#!/usr/bin/env bash
set -euo pipefail

# 基于脚本位置定位项目根目录
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

# 平台部署会注入 PORT=5000（= 对外入口端口），后端绝不能复用它：否则后端先绑 5000、
# 静态服务再绑 5000 直接 EADDRINUSE 秒退（2026-12-31 线上故障根因）。
# 所以后端用独立的内部端口 BACKEND_PORT（默认 3001），静态服务用 DEPLOY_RUN_PORT（默认 5000，平台对外口）。
BACKEND_PORT="${BACKEND_PORT:-3001}"
DEPLOY_RUN_PORT="${DEPLOY_RUN_PORT:-5000}"

# SQLITE_PATH 仅 local 模式生效（Supabase 模式下 storage.js 根本不读它，存档走托管库）。
# 未配置 Supabase 时把库落在工作区内：沙箱仅快照 /workspace/projects，/root 非持久。
export SQLITE_PATH="${SQLITE_PATH:-$PROJECT_DIR/backend/data/local_dev.db}"

WEB_LOG=/tmp/coze-deploy-web.log
BACKEND_LOG=/tmp/coze-deploy-backend.log

# 清理静态端口与后端内部端口残留进程（绝不碰 9000）：fuser 不一定存在，scripts/kill_port.sh 用 ss 兜底
bash "$PROJECT_DIR/scripts/kill_port.sh" "$DEPLOY_RUN_PORT"
if [ "$BACKEND_PORT" != "9000" ]; then
    bash "$PROJECT_DIR/scripts/kill_port.sh" "$BACKEND_PORT"
fi
sleep 1

# 启动后端 API（后台，端口显式传给子进程，屏蔽平台注入的 PORT）
echo "[coze-deploy-run] 启动后端 API 服务 (端口 $BACKEND_PORT)..."
cd backend
if [ ! -d "node_modules" ]; then
    pnpm install --frozen-lockfile 2>/dev/null || pnpm install
fi
PORT="$BACKEND_PORT" nohup node src/server.js > "$BACKEND_LOG" 2>&1 &
BACKEND_PID=$!
echo "[coze-deploy-run] 后端 PID: $BACKEND_PID"
sleep 2

# 检查后端是否启动成功
BACKEND_CODE=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$BACKEND_PORT/api/health" 2>/dev/null || echo "000")
if [ "$BACKEND_CODE" = "200" ]; then
    echo "[coze-deploy-run] 后端 API 已启动"
else
    echo "[coze-deploy-run] 后端可能未成功启动 (health=$BACKEND_CODE)，检查日志: $BACKEND_LOG"
fi

# 回到项目根目录，启动 Web 静态服务（后台）
cd "$PROJECT_DIR"
echo "[coze-deploy-run] 启动 Web 静态服务 (端口 $DEPLOY_RUN_PORT)..."

# 静态服务 + /api 反代必须走带代理的实现：前端会调用 /api/*（注册/登录/游客会话、云端存档），
# 裸静态服务器不做代理 → 部署环境所有 API 请求 404。
# 目录必须是 godot_project/web_build（Godot 导出产物）：正式域名此前服务 web_prototype，
# 那是 7-21 的纯静态教学关原型，只调 /api/auth/*，没有 /api/saves → 线上完全没有存档功能。
# 反代目标跟随 BACKEND_PORT，避免改了后端端口而代理仍指向 3000。
#
# 用 node 版 web_static_server.js 而不是 python 版 proxy_server.py：
# 平台部署只接受一个运行时（.coze [project].requires = ["nodejs-24"]），
# 声明两个运行时会在 deploy 时直接 E5000 "project.requires only supports one runtime"。
# 两者行为等价（静态文件/MIME//api 反代//kb 路由/入口 302 版本戳），本地预览仍用 python 版。
export BACKEND_URL="${BACKEND_URL:-http://127.0.0.1:$BACKEND_PORT}"
nohup node "$PROJECT_DIR/scripts/web_static_server.js" --port "$DEPLOY_RUN_PORT" --directory "$PROJECT_DIR/godot_project/web_build" > "$WEB_LOG" 2>&1 &
STATIC_PID=$!
echo "[coze-deploy-run] 静态服务 PID: $STATIC_PID"
sleep 2

STATIC_CODE=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$DEPLOY_RUN_PORT/" 2>/dev/null || echo "000")
echo "[coze-deploy-run] 端口探测: 静态 $DEPLOY_RUN_PORT -> HTTP $STATIC_CODE (pid $STATIC_PID)，后端 $BACKEND_PORT -> HTTP $BACKEND_CODE (pid $BACKEND_PID)"
if [ "$STATIC_CODE" = "000" ]; then
    echo "[coze-deploy-run] 静态服务未响应，日志 ($WEB_LOG) 尾部:"
    tail -20 "$WEB_LOG" 2>&1 || true
fi

# 保活：主进程常驻等待后台服务（与原先 exec 前台等价）
wait || true
