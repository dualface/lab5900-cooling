#!/bin/bash
# 把本仓库的配置安装到 lab5900 (Ryzen 9 5900XT + ROG STRIX X570-E GAMING) 并启用服务。
# 只适用于这台机器的硬件: 依赖 nct6798 (pwm1=CHA_FAN1, pwm2=CPU_FAN) 与 k10temp 的 Tctl。
# 用法: sudo ./install.sh
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID -eq 0 ]] || { echo "run as root: sudo $0" >&2; exit 1; }

install -m 755 bin/fantui /usr/local/bin/fantui
install -m 755 sbin/cha-fan-curve.sh /usr/local/sbin/cha-fan-curve.sh
install -m 755 sbin/cpu-maxfreq.sh /usr/local/sbin/cpu-maxfreq.sh
install -m 644 systemd/cha-fan-curve.service /etc/systemd/system/cha-fan-curve.service
install -m 644 systemd/cpu-maxfreq.service /etc/systemd/system/cpu-maxfreq.service
install -m 644 modules-load.d/nct6775.conf /etc/modules-load.d/nct6775.conf

modprobe nct6775
systemctl daemon-reload
systemctl enable cha-fan-curve.service cpu-maxfreq.service
systemctl restart cha-fan-curve.service cpu-maxfreq.service
systemctl --no-pager --lines=0 status cha-fan-curve.service cpu-maxfreq.service
