#!/bin/bash
# 最简测试 - 只写一个文件
# 如果这个都闪退，说明脚本框架不对

export HOME=/root

echo "hello world - rglink probe test" > /tmp/rglink-test.txt
echo "时间: $(date)" >> /tmp/rglink-test.txt
echo "用户: $(id)" >> /tmp/rglink-test.txt

# 也写到 TF 卡上（脚本本身所在目录）
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
echo "SCRIPT_DIR=$SCRIPT_DIR" >> /tmp/rglink-test.txt
echo "$SCRIPT_DIR" > "$SCRIPT_DIR/rglink-test-output.txt"

# 留个标记
touch /tmp/rglink-ran 2>/dev/null

sleep 3
exit 0
