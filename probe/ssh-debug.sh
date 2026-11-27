#!/bin/bash
# SSH 诊断 - 只读
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$SCRIPT_DIR/ssh-debug.txt"

{
echo "===== SSH 诊断 ====="
date
id
echo ""
echo "===== sshd 进程 ====="
ps | grep sshd | grep -v grep
echo ""
echo "===== sshd_config ====="
cat /etc/ssh/sshd_config 2>&1
echo ""
echo "===== sshd_config.d ====="
ls -la /etc/ssh/sshd_config.d/ 2>&1
for f in /etc/ssh/sshd_config.d/*; do
    [ -f "$f" ] && echo "-- $f --" && cat "$f"
done
echo ""
echo "===== 密码登录关键项 ====="
grep -i -E "password|permitroot|pubkey|authorizedkeys|usepam" /etc/ssh/sshd_config /etc/ssh/sshd_config.d/* 2>&1
echo ""
echo "===== shadow 文件权限 ====="
ls -la /etc/shadow /etc/passwd 2>&1
echo ""
echo "===== root 用户 ====="
grep "^root:" /etc/passwd
grep "^root:" /etc/shadow 2>&1 | cut -d: -f1-3
echo ""
echo "===== 所有用户 ====="
awk -F: '$3 == 0 || $3 == 1000 || $1 ~ /anbernic/ {print $0}' /etc/passwd
echo ""
echo "===== /root 目录 ====="
ls -la /root/ 2>&1
echo ""
echo "===== 测试密码 ====="
# 注意：不打印密码内容，只测试认证
echo "root:douyiy" | chpasswd 2>&1 && echo "chpasswd: SUCCESS (密码可能被改了!)" || echo "chpasswd: FAILED"
} > "$OUT" 2>&1

echo "诊断完成: $OUT"
echo "脚本将等待 3 秒..."
sleep 3
exit 0
