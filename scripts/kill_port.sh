#!/usr/bin/env bash
# 清理指定端口的残留监听进程（供 coze-*-run.sh source）。
# fuser 在部分精简镜像里不存在（本沙箱即如此），此前 `fuser -k ... || true` 是空操作，
# 导致残留代理占着 5000 让新进程 bind 失败。这里用 ss 兜底，绝不碰 9000。

kill_port() {
    local port="$1"
    if [ -z "$port" ]; then
        return 0
    fi
    if [ "$port" = "9000" ]; then
        echo "[kill_port] 拒绝操作保留端口 9000" >&2
        return 1
    fi
    if command -v fuser >/dev/null 2>&1; then
        fuser -k "${port}/tcp" 2>/dev/null || true
        return 0
    fi
    local pid
    for pid in $(ss -ltnp 2>/dev/null | grep -E ":${port} " | grep -oP 'pid=\K[0-9]+' | sort -u); do
        if [ "$pid" != "$$" ]; then
            kill "$pid" 2>/dev/null || true
            echo "[kill_port] 已结束占用 ${port} 的进程 ${pid}"
        fi
    done
    return 0
}

kill_port "${1:-}"
