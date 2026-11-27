#!/bin/sh
# 从掌机拉回实际在跑的脚本和配置（通过 cat 输出，本地保存）
# 用法：python rg_ssh.py <IP> "@pull-files.sh" > 输出文件

PORTS=/mnt/sdcard/ROMS/PORTS
ML=/mnt/data/rglink/moonlight
OUT=/tmp/pulled
mkdir -p "$OUT"

echo "=== 串流电脑.txt ===" > "$OUT/串流电脑.txt"
cat "$PORTS/串流电脑.txt" >> "$OUT/串流电脑.txt" 2>/dev/null

echo "=== 串流-电脑1.sh ===" > "$OUT/串流-电脑1.sh"
cat "$PORTS/串流-电脑1.sh" >> "$OUT/串流-电脑1.sh" 2>/dev/null

echo "=== 串流-电脑2.sh ===" > "$OUT/串流-电脑2.sh"
cat "$PORTS/串流-电脑2.sh" >> "$OUT/串流-电脑2.sh" 2>/dev/null

echo "=== 串流-电脑3.sh ===" > "$OUT/串流-电脑3.sh"
cat "$PORTS/串流-电脑3.sh" >> "$OUT/串流-电脑3.sh" 2>/dev/null

echo "=== 串流-配对.sh ===" > "$OUT/串流-配对.sh"
cat "$PORTS/串流-配对.sh" >> "$OUT/串流-配对.sh" 2>/dev/null

echo "=== gp.txt (SDL 映射) ===" > "$OUT/gp.txt"
cat "$ML/gp.txt" >> "$OUT/gp.txt" 2>/dev/null

echo "=== ARCADE.csv (自动选核) ===" > "$OUT/ARCADE.csv"
cat /mnt/mmc/anbernic/autocores/ARCADE.csv >> "$OUT/ARCADE.csv" 2>/dev/null

echo "=== autostart (Tailscale自启) ===" > "$OUT/autostart"
cat /mnt/mmc/anbernic/autostart >> "$OUT/autostart" 2>/dev/null

echo "=== 拉取完成，文件在 /tmp/pulled ==="
ls -la "$OUT/"
