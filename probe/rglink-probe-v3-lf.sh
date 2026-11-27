#!/bin/bash
# RGLink 探测 v3
# 路径已知：TF卡=/mnt/mmc

export HOME=/root
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$SCRIPT_DIR/rglink-probe-output"
mkdir -p "$OUT_DIR" 2>/dev/null
LOG="$OUT_DIR/probe.log"

echo "===== RGLink Probe v3 =====" > "$LOG"
echo "时间: $(date)" >> "$LOG"
echo "用户: $(id)" >> "$LOG"
echo "SCRIPT_DIR: $SCRIPT_DIR" >> "$LOG"
echo "HOME: $HOME" >> "$LOG"
echo "" >> "$LOG"

echo "===== 内核 =====" >> "$LOG"
uname -a >> "$LOG" 2>&1
getconf LONG_BIT >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== 挂载 =====" >> "$LOG"
mount >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== 根目录 =====" >> "$LOG"
ls / >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== /opt =====" >> "$LOG"
ls /opt >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== /roms =====" >> "$LOG"
ls /roms >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== /mnt =====" >> "$LOG"
ls /mnt >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== 关键程序路径 =====" >> "$LOG"
for cmd in retroarch moonlight moonlight-embedded sshd tailscale wg python3 bash sh busybox wpa_supplicant hostapd iw ip ifconfig; do
    printf '%-20s ' "$cmd" >> "$LOG"
    which "$cmd" >> "$LOG" 2>&1 || echo "not found" >> "$LOG"
done
echo "" >> "$LOG"

echo "===== RetroArch 版本 =====" >> "$LOG"
retroarch --version >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== 查找 RetroArch/Moonlight =====" >> "$LOG"
find / -maxdepth 5 -name 'retroarch' 2>/dev/null >> "$LOG"
find / -maxdepth 5 -name 'moonlight' -o -name 'moonlight-embedded' 2>/dev/null >> "$LOG"
echo "" >> "$LOG"

echo "===== GBA 核心 =====" >> "$LOG"
find / -maxdepth 6 -name '*mgba*.so' 2>/dev/null >> "$LOG"
find / -maxdepth 6 -name '*gpsp*.so' 2>/dev/null >> "$LOG"
find / -maxdepth 6 -iname '*libretro*gba*' 2>/dev/null >> "$LOG"
echo "" >> "$LOG"

echo "===== 配置文件 =====" >> "$LOG"
find / -maxdepth 6 -iname 'retroarch.cfg' 2>/dev/null >> "$LOG"
echo "" >> "$LOG"

echo "===== SSH =====" >> "$LOG"
ls /etc/ssh/ >> "$LOG" 2>&1
echo "sshd process:" >> "$LOG"
ps | grep sshd | grep -v grep >> "$LOG" 2>&1
echo "dropbear process:" >> "$LOG"
ps | grep dropbear | grep -v grep >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== 网络 =====" >> "$LOG"
ifconfig >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== TUN/TAP =====" >> "$LOG"
ls /dev/net/ >> "$LOG" 2>&1
cat /proc/modules >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== PortMaster =====" >> "$LOG"
ls /opt/system/Tools/PortMaster/ >> "$LOG" 2>&1
ls /opt/tools/PortMaster/ >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== /etc/os-release =====" >> "$LOG"
cat /etc/os-release >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== /version =====" >> "$LOG"
cat /version >> "$LOG" 2>&1
cat /etc/fw_version >> "$LOG" 2>&1
echo "" >> "$LOG"

echo "===== 系统二进制哈希 =====" >> "$LOG"
for f in $(find / -maxdepth 5 -type f \( -name 'retroarch' -o -name 'moonlight' \) 2>/dev/null); do
    if [ -r "$f" ]; then
        sha256sum "$f" >> "$LOG" 2>&1 || echo "sha256 unavailable for $f" >> "$LOG"
    fi
done
echo "" >> "$LOG"

echo "===== 完成 =====" >> "$LOG"
echo "LOG=$LOG"

# 留标记
touch "$OUT_DIR/DONE" 2>/dev/null
touch /tmp/rglink-probe-done 2>/dev/null

exit 0
