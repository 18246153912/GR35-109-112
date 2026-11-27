#!/bin/sh
# RG35XX Pro Netplay + 串流 一键部署
# 用法: bash deploy-all.sh
# 部署完成后:
#   对战: bash /mnt/data/rglink/netplay-host.sh [gba|mame]
#         bash /mnt/data/rglink/netplay-join.sh [gba|mame]
#   装 Tailscale (跨网络): bash /mnt/data/rglink/tailscale-install.sh
#   串流: moonlight pair <PC-IP> / moonlight stream <PC-IP>

set -u
TARGET=/mnt/data/rglink

echo '=========================================='
echo '  RG35XX Pro 一键部署'
echo '=========================================='
echo ''

mkdir -p "$TARGET" "$TARGET/runtime"

echo '[1/5] 部署统一 Netplay Host 脚本 ...'
cat > "$TARGET/netplay-host.sh" << 'SCRIPT_EOF'
#!/bin/sh
MODE=${1:-gba}
RETROARCH=/mnt/vendor/deep/retro/retroarch
if [ "$MODE" = "mame" ]; then
    CORE=/mnt/vendor/deep/retro/cores/mame2003_plus_libretro.so
    DEFAULT_ROM_DIR=/mnt/sdcard/ROMS/MAME
else
    CORE=/mnt/vendor/deep/retro/cores/mgba_libretro.so
    DEFAULT_ROM_DIR=/mnt/sdcard/ROMS/GBA
fi
echo "=== Netplay Host ($MODE) ==="
if command -v tailscale >/dev/null 2>&1; then
    TS_IP=$(tailscale ip -4 2>/dev/null | head -1)
    if [ -n "$TS_IP" ]; then
        echo "Tailscale IP: $TS_IP"
        HOST_IP="$TS_IP"
    fi
fi
if [ -z "${HOST_IP:-}" ]; then
    HOST_IP=$(ip -4 addr show wlan0 | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -1)
fi
echo -n "ROM 完整路径 (回车从 $DEFAULT_ROM_DIR 选): "
read ROM_INPUT
if [ -z "$ROM_INPUT" ]; then
    ls "$DEFAULT_ROM_DIR"/*.{gba,GBA,zip,ZIP} 2>/dev/null | head -30
    echo -n '文件名: '; read ROM_NAME
    ROM="$DEFAULT_ROM_DIR/$ROM_NAME"
else
    ROM="$ROM_INPUT"
fi
[ -f "$ROM" ] || { echo "ROM 不存在: $ROM"; exit 1; }
RH=$(sha256sum "$ROM" | cut -c1-16)
CH=$(sha256sum "$CORE" | cut -c1-16)
FP=$(printf '%s%s' "$CH" "$RH" | sha256sum | cut -c1-12)
HC="${HOST_IP}-${FP}"
echo ""; echo "HOST CODE: $HC"; echo "按回车启动..."; read dummy
exec $RETROARCH -L $CORE --host --port=55435 "$ROM"
SCRIPT_EOF
chmod +x "$TARGET/netplay-host.sh"

echo '[2/5] 部署统一 Netplay Join 脚本 ...'
cat > "$TARGET/netplay-join.sh" << 'SCRIPT_EOF'
#!/bin/sh
MODE=${1:-gba}
RETROARCH=/mnt/vendor/deep/retro/retroarch
if [ "$MODE" = "mame" ]; then
    CORE=/mnt/vendor/deep/retro/cores/mame2003_plus_libretro.so
    DEFAULT_ROM_DIR=/mnt/sdcard/ROMS/MAME
else
    CORE=/mnt/vendor/deep/retro/cores/mgba_libretro.so
    DEFAULT_ROM_DIR=/mnt/sdcard/ROMS/GBA
fi
echo "=== Netplay Join ($MODE) ==="
if command -v tailscale >/dev/null 2>&1; then
    TS_IP=$(tailscale ip -4 2>/dev/null | head -1)
    [ -n "$TS_IP" ] && echo "Tailscale IP: $TS_IP"
fi
echo -n 'Host Code: '; read HC
HOST_IP="${HC%-*}"; EXP_FP="${HC##*-}"
echo -n "ROM 完整路径 (回车从 $DEFAULT_ROM_DIR 选): "
read ROM_INPUT
if [ -z "$ROM_INPUT" ]; then
    ls "$DEFAULT_ROM_DIR"/*.{gba,GBA,zip,ZIP} 2>/dev/null | head -30
    echo -n '文件名: '; read ROM_NAME
    ROM="$DEFAULT_ROM_DIR/$ROM_NAME"
else
    ROM="$ROM_INPUT"
fi
[ -f "$ROM" ] || { echo "ROM 不存在: $ROM"; exit 1; }
RH=$(sha256sum "$ROM" | cut -c1-16)
CH=$(sha256sum "$CORE" | cut -c1-16)
MY_FP=$(printf '%s%s' "$CH" "$RH" | sha256sum | cut -c1-12)
[ "$MY_FP" = "$EXP_FP" ] || { echo "不匹配! 主机=$EXP_FP 本机=$MY_FP"; read dummy; exit 1; }
echo "连接到 $HOST_IP ..."; read dummy
exec $RETROARCH -L $CORE --connect="$HOST_IP" --port=55435 "$ROM"
SCRIPT_EOF
chmod +x "$TARGET/netplay-join.sh"

echo '[3/5] 部署 Tailscale 安装脚本 ...'
cat > "$TARGET/tailscale-install.sh" << 'SCRIPT_EOF'
#!/bin/sh
echo "=== Tailscale 安装 ==="
if command -v tailscale >/dev/null 2>&1; then
    echo "已安装: $(tailscale version 2>&1 | head -2)"
    echo -n "重新安装? (y/N): "; read A
    [ "$A" != "y" ] && exit 0
fi
curl -fsSL https://tailscale.com/install.sh | sh
systemctl enable tailscaled 2>/dev/null; systemctl start tailscaled 2>/dev/null
echo ""
echo "=== 完成 ==="
echo "1. 执行: tailscale up"
echo "2. 浏览器打开 https://login.tailscale.com 登录授权"
echo "3. 执行: tailscale ip -4   (拿到 100.64.x.x 虚拟 IP)"
echo "4. 另一台掌机重复以上步骤"
SCRIPT_EOF
chmod +x "$TARGET/tailscale-install.sh"

echo '[4/5] 部署 PC 串流快捷命令（多电脑）...'
cat > "$TARGET/stream-pc.sh" << 'SCRIPT_EOF'
#!/bin/sh
# Moonlight Embedded 2.7.0 真机确认；每台电脑存独立配置，换电脑只需重新 pair
# 用法:
#   bash stream-pc.sh pair <PC-IP>
#   bash stream-pc.sh stream <PC-IP>
#   bash stream-pc.sh list
#   bash stream-pc.sh remove <PC-IP>

ACTION=${1:-}
HOST=${2:-}
CONFIG_DIR=/mnt/data/rglink/moonlight-configs
mkdir -p "$CONFIG_DIR"

host_config() {
    SAFE=$(echo "$1" | tr '/:' '__')
    echo "$CONFIG_DIR/${SAFE}.conf"
}

case "$ACTION" in
    pair)
        [ -z "$HOST" ] && { echo "用法: $0 pair <PC-IP>"; exit 1; }
        CFG=$(host_config "$HOST")
        echo "配对 $HOST（电脑上会显示 PIN）"
        echo "按回车开始..."; read dummy
        moonlight pair -config "$CFG" "$HOST"
        echo "下次串流: bash $0 stream $HOST"
        ;;
    stream)
        [ -z "$HOST" ] && { echo "用法: $0 stream <PC-IP>"; exit 1; }
        CFG=$(host_config "$HOST")
        [ -f "$CFG" ] || echo "警告: $HOST 尚未配对，可能连接失败"
        if [ -f "$CFG" ]; then
            moonlight stream -config "$CFG" \
                -width 640 -height 480 -fps 30 -bitrate 6000 \
                -codec h264 -app Desktop -remote auto "$HOST"
        else
            moonlight stream \
                -width 640 -height 480 -fps 30 -bitrate 6000 \
                -codec h264 -app Desktop -remote auto "$HOST"
        fi
        ;;
    list)
        echo "已配对的电脑:"
        ls "$CONFIG_DIR"/*.conf 2>/dev/null | while read -r f; do
            echo "  - $(basename "$f" .conf | tr '__' '/:')"
        done
        ;;
    remove)
        [ -z "$HOST" ] && { echo "用法: $0 remove <PC-IP>"; exit 1; }
        rm -f "$(host_config "$HOST")"
        echo "已移除 $HOST 的配对配置"
        ;;
    *)
        echo "用法: $0 pair|stream|list|remove [PC-IP]"
        ;;
esac
SCRIPT_EOF
chmod +x "$TARGET/stream-pc.sh"

echo '[5/5] 部署完成，检查文件 ...'
echo ''
ls -la "$TARGET/"
echo ''
echo '=========================================='
echo '  部署完成! 使用方法:'
echo ''
echo '  局域网对战 (GBA):'
echo "    bash $TARGET/netplay-host.sh gba"
echo "    bash $TARGET/netplay-join.sh gba"
echo ''
echo '  MAME 对战:'
echo "    bash $TARGET/netplay-host.sh mame"
echo "    bash $TARGET/netplay-join.sh mame"
echo ''
echo '  PC 串流:'
echo "    bash $TARGET/stream-pc.sh pair <PC-IP>"
echo "    bash $TARGET/stream-pc.sh stream <PC-IP>"
echo ''
echo '  跨网络 (两台都装):'
echo "    bash $TARGET/tailscale-install.sh"
echo '=========================================='
