#!/usr/bin/env bash
set -euo pipefail

# 基于脚本位置定位项目根目录
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

echo "[coze-deploy-build] 安装后端依赖..."
cd backend
if [ ! -d "node_modules" ]; then
    pnpm install --frozen-lockfile 2>/dev/null || pnpm install
fi
cd "$PROJECT_DIR"

# 正式域名的静态目录是 godot_project/web_build（Godot Web 导出产物）。
# index.pck / index.wasm 在 .gitignore 里，若部署产物丢了大文件，页面只会白屏且无报错线索，
# 所以在构建阶段就显式校验，缺失直接失败（沙箱内用 Godot 重新导出即可）。
WEB_DIR="$PROJECT_DIR/godot_project/web_build"
for f in index.html index.js index.wasm index.pck; do
    if [ ! -s "$WEB_DIR/$f" ]; then
        echo "[coze-deploy-build] ERROR 缺少 Web 构建产物 godot_project/web_build/$f，Game 无法启动" >&2
        exit 1
    fi
done
echo "[coze-deploy-build] Web 构建产物就绪 (index.pck $(du -h "$WEB_DIR/index.pck" | cut -f1))"

echo "[coze-deploy-build] 构建完成"
