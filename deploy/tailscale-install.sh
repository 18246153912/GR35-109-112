#!/bin/sh
# Tailscale 一键安装 (RG35XX Pro, Ubuntu 22.04 aarch64)
# 用法: bash tailscale-install.sh
# 安装后需在浏览器登录 https://login.tailscale.com 授权

echo '========== Tailscale 安装 =========='
echo ''

if command -v tailscale >/dev/null 2>&1; then
    echo "Tailscale 已安装: $(tailscale version 2>&1)"
    echo ''
    echo -n '是否重新安装? (y/N): '
    read ANSWER
    case "$ANSWER" in
        y|Y) ;;
        *) echo '跳过'; exit 0 ;;
    esac
fi

echo '添加 Tailscale 官方源 ...'
curl -fsSL https://tailscale.com/install.sh | sh

if [ $? -ne 0 ]; then
    echo ''
    echo '官方脚本失败，尝试 apt ...'
    curl -fsSL https://pkgs.tailscale.com/stable/ubuntu/jammy.noarmor.gpg | tee /usr/share/keyrings/tailscale-archive-keyring.gpg >/dev/null
    curl -fsSL https://pkgs.tailscale.com/stable/ubuntu/jammy.tailscale-keyring.list | tee /etc/apt/sources.list.d/tailscale.list >/dev/null
    apt-get update && apt-get install -y tailscale
fi

echo ''
echo '启动 tailscaled 服务 ...'
systemctl enable tailscaled 2>/dev/null || true
systemctl start tailscaled 2>/dev/null || true

echo ''
echo '========== 安装完成 =========='
echo '现在执行: tailscale up'
echo '然后在浏览器打开 https://login.tailscale.com 登录你的账号'
echo ''
echo '登录成功后执行: tailscale ip -4'
echo '会显示你的虚拟 IP (100.64.x.x)，这个 IP 就是跨网络对战用的'
echo ''
echo '两台掌机都装完后，各自拿到 100.64.x.x，就可以跨网络对战了'
