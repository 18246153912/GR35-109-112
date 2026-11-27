#!/bin/sh
# GBA Netplay Host - 一键开主机
export RGLINK_ROOT=/mnt/data/rglink

RETROARCH=/mnt/vendor/deep/retro/retroarch
CORE=/mnt/vendor/deep/retro/cores/mgba_libretro.so
GBA_DIR=/mnt/sdcard/ROMS/GBA

echo '========== GBA Netplay 主机 =========='
echo ''
echo '扫描 GBA ROM (前 30 个) ...'
ls "$GBA_DIR"/*.gba 2>/dev/null | head -30 | while read -r f; do
    bn=$(basename "$f")
    echo "  $bn"
done
echo ''
echo -n '输入 ROM 文件名 (从上面选一个): '
read -r ROM_NAME
ROM="$GBA_DIR/$ROM_NAME"
if [ ! -f "$ROM" ]; then
    echo '错误: ROM 不存在'
    exit 1
fi

echo ''
echo '计算兼容性指纹 ...'
ROM_HASH=$(sha256sum "$ROM" | cut -c1-16)
CORE_HASH=$(sha256sum "$CORE" | cut -c1-16)
HOST_IP=$(ip -4 addr show wlan0 | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -1)
FINGERPRINT=$(printf '%s%s' "$CORE_HASH" "$ROM_HASH" | sha256sum | cut -c1-12)
HOST_CODE="${HOST_IP}-${FINGERPRINT}"

echo ''
echo '=========================================='
echo "  HOST CODE:  $HOST_CODE"
echo "  ROM:        $ROM_NAME"
echo "  IP:         $HOST_IP"
echo '=========================================='
echo ''
echo '把 Host Code 发给另一台掌机的玩家'
echo '然后按回车启动 RetroArch Netplay Host ...'
read dummy

exec $RETROARCH -L $CORE --host --port=55435 "$ROM"
