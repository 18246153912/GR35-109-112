#!/bin/sh
# RG35XX Pro 原厂固件 Ports 入口脚本
# 把这个文件放到 TF 卡的 Ports 目录里，同时确保 collect.sh 在同一 TF 卡上
# 脚本会自动在多个常见位置查找 collect.sh

set -u

# 1. 先找 collect.sh：在脚本所在目录的几个候选位置
find_collect() {
    local candidates
    candidates=$(CDPATH= cd -P "$(dirname "$0")" 2>/dev/null && pwd)
    candidates="${candidates} $(CDPATH= cd -P "$(dirname "$0")/.." 2>/dev/null && pwd)"
    candidates="${candidates} $(CDPATH= cd -P "$(dirname "$0")/../probe" 2>/dev/null && pwd)"
    candidates="${candidates} $(CDPATH= cd -P "$(dirname "$0")/../../probe" 2>/dev/null && pwd)"
    for dir in $candidates; do
        if [ -f "$dir/collect.sh" ]; then
            echo "$dir/collect.sh"
            return 0
        fi
    done
    # 兜底：直接从 /mnt /media 扫
    for mount in /mnt/sdcard /mnt/extsd /mnt/SDCARD /mnt/SDCARD2 /media/sdcard /media/extsd; do
        for sub in "" "/probe" "/Ports/../probe" "/Ports"; do
            if [ -f "${mount}${sub}/collect.sh" ]; then
                echo "${mount}${sub}/collect.sh"
                return 0
            fi
        done
    done
    return 1
}

SCRIPT_DIR=$(CDPATH= cd -P "$(dirname "$0")" 2>/dev/null && pwd)
COLLECT_SH=$(find_collect) || {
    echo "ERROR: collect.sh not found anywhere on TF card"
    echo "Make sure collect.sh is in the same probe folder as this script"
    exit 1
}

# 输出目录：优先在 collect.sh 同目录下的 output
COLLECT_DIR=$(dirname "$COLLECT_SH")
OUT_DIR="$COLLECT_DIR/output"

mkdir -p "$OUT_DIR" 2>/dev/null || {
    OUT_DIR="/tmp/rglink-probe"
    mkdir -p "$OUT_DIR" 2>/dev/null || {
        echo "ERROR: cannot create output dir anywhere"
        exit 1
    }
}

mkdir -p /tmp/rglink-probe 2>/dev/null

echo "=== RGLink 探测 ==="
echo "collect.sh: $COLLECT_SH"
echo "output: $OUT_DIR"

sh "$COLLECT_SH" "$OUT_DIR"
STATUS=$?

echo ""
echo "=== 探测结束 (exit=$STATUS) ==="
ls -la "$OUT_DIR"/*.log 2>/dev/null || echo "(no .log files found)"
cp "$OUT_DIR"/*.log /tmp/rglink-probe/ 2>/dev/null

echo ""
echo "日志位置: $OUT_DIR"
echo "备份: /tmp/rglink-probe/"
echo "把 .log 文件发给我就行"

exit $STATUS
