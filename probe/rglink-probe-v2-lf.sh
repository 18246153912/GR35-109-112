#!/bin/bash
# 带 PortMaster 框架的版本

export HOME=/root

if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
else
  controlfolder="/roms/ports/PortMaster"
fi

SHDIR=$(dirname "$0")

source $controlfolder/control.txt 2>/dev/null || {
    # PortMaster 不存在，降级直接跑
    OUT_DIR="$SHDIR/rglink-probe-output"
    mkdir -p "$OUT_DIR" 2>/dev/null || OUT_DIR="/tmp/rglink-probe-output" && mkdir -p "$OUT_DIR"
    {
        echo "===== RGLink Probe ====="
        date
        id
        uname -a
        echo "===== 关键程序 ====="
        which retroarch
        which moonlight
        which sshd
        echo "===== 查找 ====="
        find / -maxdepth 5 -name 'retroarch' 2>/dev/null | head -5
        find / -maxdepth 5 -name 'moonlight*' 2>/dev/null | head -5
        echo "===== 挂载 ====="
        mount | head -15
        echo "===== 网络 ====="
        ifconfig 2>/dev/null | head -20
        echo "===== SSH ====="
        ls /etc/ssh/ 2>/dev/null
        ps | grep sshd | grep -v grep
        echo "===== 目录 ====="
        for d in /opt /roms /mnt; do
            [ -d "$d" ] && echo "-- $d --" && ls "$d" | head -10
        done
        echo "===== 配置 ====="
        find / -maxdepth 5 -iname 'retroarch.cfg' 2>/dev/null | head -5
        echo "===== 完成 ====="
    } > "$OUT_DIR/probe.log" 2>&1
    exit 0
}

get_controls 2>/dev/null

$ESUDO chmod 666 /dev/tty0 2>/dev/null || true
printf "\033c" > /dev/tty0 2>/dev/null || true

OUT_DIR="$SHDIR/rglink-probe-output"
mkdir -p "$OUT_DIR" 2>/dev/null

{
    echo "===== RGLink Probe ====="
    date
    id
    uname -a
    echo "===== 关键程序 ====="
    which retroarch 2>&1; retroarch --version 2>&1 | head -3
    which moonlight 2>&1
    which moonlight-embedded 2>&1
    which sshd 2>&1
    which tailscale 2>&1
    which wg 2>&1
    echo "===== 查找 ====="
    find / -maxdepth 5 -name 'retroarch' 2>/dev/null | head -5
    find / -maxdepth 5 -name 'moonlight*' 2>/dev/null | head -5
    find / -maxdepth 6 -iname '*mgba*.so' 2>/dev/null | head -5
    echo "===== 挂载 ====="
    mount 2>&1 | head -15
    echo "===== 网络 ====="
    ifconfig 2>&1 | head -25
    echo "===== SSH ====="
    ls /etc/ssh/ 2>&1
    ps 2>&1 | grep sshd | grep -v grep
    echo "===== 目录 ====="
    for d in /opt /roms /mnt /usr; do
        [ -d "$d" ] && echo "-- $d --" && ls "$d" 2>&1 | head -10
    done
    echo "===== 配置 ====="
    find / -maxdepth 5 -iname 'retroarch.cfg' 2>/dev/null | head -5
    echo "===== 完成 ====="
} | tee "$OUT_DIR/probe.log"

echo "探测完成。日志: $OUT_DIR/probe.log"
sleep 5
exit 0
