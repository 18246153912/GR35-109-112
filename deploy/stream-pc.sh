#!/bin/sh
# Moonlight Embedded 2.7.0 - 多电脑串流管理
# 真机确认: 支持 -config 加载独立配置，每台电脑一个 config 文件
#
# 用法:
#   bash stream-pc.sh pair <电脑IP或主机名>           # 配对新电脑
#   bash stream-pc.sh stream <电脑IP或主机名>         # 串流已配对的电脑
#   bash stream-pc.sh list                            # 列出已配对的电脑
#   bash stream-pc.sh remove <电脑IP或主机名>         # 移除某台电脑配对
#
# 换电脑只需要 pair 一次，以后直接 stream 就行

ACTION=${1:-}
HOST=${2:-}
TARGET=/mnt/data/rglink
CONFIG_DIR="$TARGET/moonlight-configs"
mkdir -p "$CONFIG_DIR"

# 根据主机名生成配置文件路径
host_config() {
    local H=$1
    local SAFE=$(echo "$H" | tr '/:' '__')
    echo "$CONFIG_DIR/${SAFE}.conf"
}

# 自动检测 Tailscale / 局域网
auto_ip() {
    if command -v tailscale >/dev/null 2>&1; then
        TS_IP=$(tailscale ip -4 2>/dev/null | head -1)
        [ -n "$TS_IP" ] && { echo "$TS_IP"; return; }
    fi
    ip -4 addr show wlan0 | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -1
}

case "$ACTION" in
    pair)
        [ -z "$HOST" ] && { echo "用法: $0 pair <电脑IP>"; exit 1; }
        CFG=$(host_config "$HOST")
        echo "=== 配对 $HOST ==="
        echo "配置文件: $CFG"
        echo ''
        echo "电脑上会弹一个 PIN 码，把它记下来"
        echo "按回车开始配对 ..."; read dummy
        moonlight pair -config "$CFG" "$HOST"
        echo ''
        echo "=== 配对完成 ==="
        echo "下次串流: bash $0 stream $HOST"
        ;;

    stream)
        [ -z "$HOST" ] && { echo "用法: $0 stream <电脑IP>"; exit 1; }
        CFG=$(host_config "$HOST")
        if [ ! -f "$CFG" ]; then
            echo "警告: $HOST 还没配对"
            echo "先执行: bash $0 pair $HOST"
            echo ''
            echo '即使没配对，尝试连接（可能会失败）...'
        fi
        echo "=== 串流 $HOST ==="
        if [ -f "$CFG" ]; then
            echo "使用配置: $CFG"
            moonlight stream \
                -config "$CFG" \
                -width 640 -height 480 \
                -fps 30 -bitrate 6000 \
                -codec h264 -app Desktop \
                -remote auto \
                "$HOST"
        else
            moonlight stream \
                -width 640 -height 480 \
                -fps 30 -bitrate 6000 \
                -codec h264 -app Desktop \
                -remote auto \
                "$HOST"
        fi
        ;;

    list)
        echo "=== 已配对的电脑 ==="
        if [ -z "$(ls "$CONFIG_DIR" 2>/dev/null)" ]; then
            echo "(暂无)"
        else
            for f in "$CONFIG_DIR"/*.conf; do
                [ -f "$f" ] || continue
                BASENAME=$(basename "$f" .conf | tr '__' '/:')
                echo "  - $BASENAME"
            done
        fi
        ;;

    remove)
        [ -z "$HOST" ] && { echo "用法: $0 remove <电脑IP>"; exit 1; }
        CFG=$(host_config "$HOST")
        if [ -f "$CFG" ]; then
            rm -f "$CFG"
            echo "已移除: $HOST ($CFG)"
        else
            echo "没找到 $HOST 的配对配置"
        fi
        ;;

    *)
        echo "=== Moonlight 串流管理 ==="
        echo ""
        echo "用法:"
        echo "  bash $0 pair <电脑IP>       配对新电脑"
        echo "  bash $0 stream <电脑IP>     串流"
        echo "  bash $0 list                列出已配对的电脑"
        echo "  bash $0 remove <电脑IP>     移除配对"
        echo ""
        echo "当前掌机 IP: $(auto_ip)"
        ;;
esac
