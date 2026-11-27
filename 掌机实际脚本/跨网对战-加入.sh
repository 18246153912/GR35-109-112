#!/bin/sh
# 跨网对战 - 加入方
# 放在 /mnt/sdcard/ROMS/PORTS/，从菜单启动
exec >/tmp/netplay-join.log 2>&1

# 在这里填主机的 Tailscale IP
HOST_IP=${1:-"100.0.0.0"}
HOST_PORT=55435

if [ "$HOST_IP" = "100.0.0.0" ]; then
    echo "请在脚本里填主机的 Tailscale IP"
    echo "或运行：sh 跨网对战-加入.sh <主机IP>"
    sleep 3
    exit 1
fi

# Tailscale 启动确认
TSIP=$(/opt/tailscale/tailscale ip -4 2>/dev/null | grep -v 'fd7a' | head -1)
if [ -z "$TSIP" ]; then
    /opt/tailscale/tailscale up 2>/dev/null &
    sleep 5
fi

# 自动读取最近一次菜单启动的 ROM 和核心
LASTCONF=$(ls -t /mnt/mmc/anbernic/autocores/*.csv 2>/dev/null | head -1)
LASTROM=$(ls -t /mnt/sdcard/ROMS/*/*.zip /mnt/sdcard/ROMS/*/*.rom 2>/dev/null | head -1)
LASTCORE=$(cat "$LASTCONF" 2>/dev/null | tail -1 | cut -d',' -f2)

echo "=== 跨网对战加入 ==="
echo "主机 IP: $HOST_IP:$HOST_PORT"
echo "ROM: $LASTROM"
echo "核心: $LASTCORE"

/mnt/vendor/deep/retro/retroarch \
    -L "/mnt/vendor/deep/retro/cores/${LASTCORE}.so" \
    "$LASTROM" \
    --netplay --netplay-join "$HOST_IP:$HOST_PORT" \
    --check-frames 900

echo "对战结束"
sleep 2
exit 0
