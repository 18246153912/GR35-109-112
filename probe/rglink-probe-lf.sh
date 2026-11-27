#!/bin/bash
# RGLink 探测 - 最简版（只读）
# 放在 F:\Roms\PORTS\ 下运行

export HOME=/root

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$SCRIPT_DIR/rglink-probe-output"
mkdir -p "$OUT_DIR" 2>/dev/null || OUT_DIR="/tmp/rglink-probe-output" && mkdir -p "$OUT_DIR"
LOG_FILE="$OUT_DIR/probe.log"

exec > >(tee -a "$LOG_FILE") 2>&1

echo "===== RGLink Probe ====="
echo "时间: $(date 2>/dev/null)"
echo "用户: $(id 2>/dev/null)"
echo "内核: $(uname -a 2>/dev/null)"
echo ""
echo "===== 挂载 ====="
mount 2>/dev/null | head -20
echo ""
echo "===== 目录 ====="
for d in /opt /usr /roms /mnt /media; do
    [ -d "$d" ] && echo "-- $d --" && ls "$d" 2>/dev/null | head -15
done
echo ""
echo "===== 关键程序 ====="
which retroarch 2>/dev/null && retroarch --version 2>/dev/null
which moonlight 2>/dev/null && moonlight --version 2>/dev/null
which moonlight-embedded 2>/dev/null
which sshd 2>/dev/null
which tailscale 2>/dev/null
which wg 2>/dev/null
echo ""
echo "===== 查找 RetroArch/Moonlight ====="
find / -maxdepth 5 -name 'retroarch' -o -name 'moonlight' -o -name 'moonlight-embedded' 2>/dev/null | head -20
echo ""
echo "===== GBA 核心 ====="
find / -maxdepth 6 -iname '*mgba*so' -o -iname '*gpsp*so' -o -iname '*libretro*gba*' 2>/dev/null | head -20
echo ""
echo "===== RetroArch 配置 ====="
find / -maxdepth 5 -iname 'retroarch.cfg' 2>/dev/null | head -10
echo ""
echo "===== SSH ====="
ps 2>/dev/null | grep -i sshd | grep -v grep
ls /etc/ssh/ 2>/dev/null
echo ""
echo "===== 网络 ====="
ifconfig 2>/dev/null | head -30
echo ""
echo "===== TUN/TAP ====="
ls /dev/net/ 2>/dev/null
cat /proc/modules 2>/dev/null | head -20
echo ""
echo "===== 探测完成 ====="
echo "日志: $LOG_FILE"

# 写一个标记文件到 /tmp 表示脚本跑过
touch /tmp/rglink-probe-ran 2>/dev/null

echo "脚本已结束，退出中..."
sleep 2
exit 0
