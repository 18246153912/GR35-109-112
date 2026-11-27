#!/bin/sh
# 跨网对战 - 主机方
# 放在 /mnt/sdcard/ROMS/PORTS/，从菜单启动
exec >/tmp/netplay-host.log 2>&1

# 自动读取最近一次菜单启动的 ROM 和核心
LASTCONF=$(ls -t /mnt/mmc/anbernic/autocores/*.csv 2>/dev/null | head -1)
LASTROM=$(ls -t /mnt/sdcard/ROMS/*/*.zip /mnt/sdcard/ROMS/*/*.rom 2>/dev/null | head -1)
LASTCORE=$(cat "$LASTCONF" 2>/dev/null | tail -1 | cut -d',' -f2)

if [ -z "$LASTROM" ] || [ -z "$LASTCORE" ]; then
    echo "找不到最近启动的游戏，请先从菜单启动一次"
    sleep 3
    exit 1
fi

# Tailscale 地址
TSIP=$(/opt/tailscale/tailscale ip -4 2>/dev/null | grep -v 'fd7a' | head -1)
if [ -z "$TSIP" ]; then
    echo "Tailscale 未启动，先等几秒"
    /opt/tailscale/tailscale up 2>/dev/null &
    sleep 5
    TSIP=$(/opt/tailscale/tailscale ip -4 2>/dev/null | grep -v 'fd7a' | head -1)
fi

echo "=== 跨网对战主机 ==="
echo "ROM: $LASTROM"
echo "核心: $LASTCORE"
echo "你的 Tailscale IP: $TSIP"
echo ""
echo "让对方在 跨网对战-加入.sh 里填你的 IP"
echo ""

# 启动 RetroArch netplay 主机
/mnt/vendor/deep/retro/retroarch \
    -L "/mnt/vendor/deep/retro/cores/${LASTCORE}.so" \
    "$LASTROM" \
    --netplay --netplay-host --netplay-port 55435 \
    --check-frames 900

echo "对战结束"
sleep 2
exit 0
