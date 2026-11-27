#!/bin/sh
# 把 /tmp/pulled 下的文件逐个输出，本地保存
for f in /tmp/pulled/*; do
    name=$(basename "$f")
    echo "=====FILE: $name====="
    cat "$f"
    echo "=====END: $name====="
done
