#!/bin/sh
# 配对：sh 串流-配对.sh [电脑序号，默认1]
exec >/tmp/pair.log 2>&1
IDX=${1:-1}
PORTS=/mnt/sdcard/ROMS/PORTS
CFG_TXT="$PORTS/串流电脑.txt"
ML=/mnt/data/rglink/moonlight
export LD_LIBRARY_PATH=/mnt/vendor/lib:$LD_LIBRARY_PATH

LINE=$(grep -v '^[[:space:]]*#' "$CFG_TXT" 2>/dev/null | grep -v '^[[:space:]]*$' | sed -n "${IDX}p")
if [ -z "$LINE" ]; then
    echo "未配置电脑$IDX，请编辑 $CFG_TXT"
    sleep 3
    exit 1
fi
IP=${LINE#*|}
mkdir -p "$ML"
[ -f "$ML/$IP.conf" ] || : > "$ML/$IP.conf"

moonlight pair -config "$ML/$IP.conf" "$IP" 2>&1 &
PID=$!
i=0
PIN=""
while [ $i -lt 30 ]; do
    sleep 1
    PIN=$(sed -n 's/.*PIN[^0-9]*\([0-9][0-9][0-9][0-9]\).*/\1/p' /tmp/pair.log | head -1)
    [ -n "$PIN" ] && break
    i=$((i+1))
done
if [ -n "$PIN" ]; then
    echo "$PIN" > "$PORTS/串流PIN.txt"
    echo "PIN=$PIN 请到电脑 Sunshine 网页 https://电脑IP:47990 输入"
fi
wait $PID
echo "配对结束"
