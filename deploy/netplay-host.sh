#!/bin/sh
# GBA/MAME Netplay 统一 Host - 自动检测局域网 IP 或 Tailscale 虚拟 IP
# 用法: bash netplay-host.sh [gba|mame]
# 默认: gba

MODE=${1:-gba}
RETROARCH=/mnt/vendor/deep/retro/retroarch

if [ "$MODE" = "mame" ]; then
    CORE=/mnt/vendor/deep/retro/cores/mame2003_plus_libretro.so
    ROM_DESC='MAME ROM (zip)'
    DEFAULT_ROM_DIR=/mnt/sdcard/ROMS/MAME
else
    CORE=/mnt/vendor/deep/retro/cores/mgba_libretro.so
    ROM_DESC='GBA ROM 文件'
    DEFAULT_ROM_DIR=/mnt/sdcard/ROMS/GBA
fi

echo "========== Netplay Host ($MODE) =========="
echo ''

# 自动检测 Tailscale 虚拟 IP
if command -v tailscale >/dev/null 2>&1; then
    TS_IP=$(tailscale ip -4 2>/dev/null | head -1)
    if [ -n "$TS_IP" ]; then
        echo "✅ Tailscale 已登录，虚拟 IP: $TS_IP"
        HOST_IP="$TS_IP"
        IS_TAILSCALE=1
    else
        echo "⚠️  Tailscale 未登录或未启动"
        IS_TAILSCALE=0
    fi
else
    IS_TAILSCALE=0
fi

# 没有 Tailscale 或没登录，用局域网 IP
if [ "$IS_TAILSCALE" -ne 1 ]; then
    HOST_IP=$(ip -4 addr show wlan0 | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -1)
    echo "📶 局域网 IP: $HOST_IP"
fi

echo ''
echo -n "输入 $ROM_DESC 完整路径 (回车默认 $DEFAULT_ROM_DIR 里选): "
read ROM_INPUT
if [ -z "$ROM_INPUT" ]; then
    ls "$DEFAULT_ROM_DIR"/*.{gba,GBA,zip,ZIP} 2>/dev/null | head -30
    echo -n '输入文件名: '
    read ROM_NAME
    ROM="$DEFAULT_ROM_DIR/$ROM_NAME"
else
    ROM="$ROM_INPUT"
fi

# 允许直接输入文件名，自动补全 ROM 目录
if [ ! -f "$ROM" ] && [ -f "$DEFAULT_ROM_DIR/$ROM" ]; then
    ROM="$DEFAULT_ROM_DIR/$ROM"
fi

[ -f "$ROM" ] || { echo "错误: ROM 不存在: $ROM"; exit 1; }

ROM_HASH=$(sha256sum "$ROM" | cut -c1-16)
CORE_HASH=$(sha256sum "$CORE" | cut -c1-16)
FP=$(printf '%s%s' "$CORE_HASH" "$ROM_HASH" | sha256sum | cut -c1-12)
HC="${HOST_IP}-${FP}"

echo ''
echo '=========================================='
echo "  MODE:        $MODE"
echo "  HOST CODE:   $HC"
echo "  ROM:         $(basename $ROM)"
if [ "$IS_TAILSCALE" -eq 1 ]; then
    echo "  NETWORK:     TAILSCALE (跨网络)"
else
    echo "  NETWORK:     局域网"
fi
echo '=========================================='
echo ''
echo "把 Host Code 发给另一台掌机"
if [ "$IS_TAILSCALE" -eq 1 ]; then
    echo "(另一台也需要装 Tailscale 并登录同一个账号)"
fi
echo ''
echo '按回车启动 RetroArch Netplay Host ...'
read dummy

exec $RETROARCH -L $CORE --host --port=55435 "$ROM"
