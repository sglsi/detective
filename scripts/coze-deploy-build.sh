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
# index.pck / index.wasm 在 .gitignore 里 → 部署代码包（只含 git 跟踪文件）拿不到它们，
# 所以把两个产物镜像到 godot_project/deploy_artifacts/（wasm 单文件 + pck 分片，均入库），
# 构建时按需还原并校验 sha256。校验失败直接报错，避免线上白屏无线索。
WEB_DIR="$PROJECT_DIR/godot_project/web_build"
ART_DIR="$PROJECT_DIR/godot_project/deploy_artifacts"
mkdir -p "$WEB_DIR"

restore_artifact() {
    local name="$1"
    [ -s "$WEB_DIR/$name" ] && return 0
    if [ "$name" = "index.pck" ]; then
        if ! ls "$ART_DIR"/index.pck.part-* >/dev/null 2>&1; then return 0; fi
        echo "[coze-deploy-build] 从 deploy_artifacts 分片还原 index.pck..."
        cat "$ART_DIR"/index.pck.part-* > "$WEB_DIR/index.pck.tmp"
        mv "$WEB_DIR/index.pck.tmp" "$WEB_DIR/index.pck"
    else
        [ -s "$ART_DIR/$name" ] || return 0
        echo "[coze-deploy-build] 从 deploy_artifacts 还原 $name..."
        cp "$ART_DIR/$name" "$WEB_DIR/$name"
    fi
}

verify_sha256() {
    local name="$1" want got
    [ -f "$ART_DIR/SHA256SUMS" ] || return 0
    want=$(awk -v n="$name" '$2 == n { print $1 }' "$ART_DIR/SHA256SUMS")
    [ -n "$want" ] || return 0
    got=$(sha256sum "$WEB_DIR/$name" | awk '{ print $1 }')
    if [ "$got" != "$want" ]; then
        echo "[coze-deploy-build] ERROR $name sha256 不匹配 want=$want got=$got（deploy_artifacts 分片可能缺失/被截断）" >&2
        exit 1
    fi
    echo "[coze-deploy-build] $name sha256 校验通过"
}

restore_artifact index.wasm
restore_artifact index.pck
for f in index.html index.js index.wasm index.pck; do
    if [ ! -s "$WEB_DIR/$f" ]; then
        echo "[coze-deploy-build] ERROR 缺少 Web 构建产物 godot_project/web_build/$f，Game 无法启动" >&2
        exit 1
    fi
done
verify_sha256 index.wasm
verify_sha256 index.pck
echo "[coze-deploy-build] Web 构建产物就绪 (index.pck $(du -h "$WEB_DIR/index.pck" | cut -f1))"

echo "[coze-deploy-build] 构建完成"
