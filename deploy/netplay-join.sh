#!/bin/sh
# GBA/MAME Netplay 统一 Join
# 用法: bash netplay-join.sh [gba|mame]
# 默认: gba

MODE=${1:-gba}
RETROARCH=/mnt/vendor/deep/retro/retroarch

if [ "$MODE" = "mame" ]; then
    CORE=/mnt/vendor/deep/retro/cores/mame2003_plus_libretro.so
    DEFAULT_ROM_DIR=/mnt/sdcard/ROMS/MAME
else
    CORE=/mnt/vendor/deep/retro/cores/mgba_libretro.so
    DEFAULT_ROM_DIR=/mnt/sdcard/ROMS/GBA
fi

echo "========== Netplay Join ($MODE) =========="
echo ''

# 检测 Tailscale 状态
if command -v tailscale >/dev/null 2>&1; then
    TS_IP=$(tailscale ip -4 2>/dev/null | head -1)
    if [ -n "$TS_IP" ]; then
        echo "✅ Tailscale 已登录，虚拟 IP: $TS_IP"
    else
        echo "⚠️  Tailscale 未登录 - 如果用 100.64.x.x 的 Host Code，请先登录 Tailscale"
    fi
fi

echo -n '输入 Host Code: '
read HOST_CODE
HOST_IP="${HOST_CODE%-*}"
EXPECTED_FP="${HOST_CODE##*-}"

echo ''
echo -n "输入 ROM 完整路径 (回车默认 $DEFAULT_ROM_DIR 里选): "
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
MY_FP=$(printf '%s%s' "$CORE_HASH" "$ROM_HASH" | sha256sum | cut -c1-12)

if [ "$MY_FP" != "$EXPECTED_FP" ]; then
    echo ''
    echo '!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!'
    echo " 兼容性不匹配!"
    echo "  主机指纹: $EXPECTED_FP"
    echo "  本机指纹: $MY_FP"
    echo ''
    echo '请确认:'
    echo '  1. 两台掌机用同一个 ROM 文件'
    echo '  2. 两台用同一个核心 (mgba / mame2003-plus)'
    echo '!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!'
    read dummy
    exit 1
fi

echo '✅ 兼容性校验通过!'
echo "🔗 连接到 $HOST_IP ..."
echo ''
echo '按回车开始连接 ...'
read dummy

exec $RETROARCH -L $CORE --connect="$HOST_IP" --port=55435 "$ROM"
