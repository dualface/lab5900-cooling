#!/bin/bash
# lab5900 / ROG STRIX X570-E GAMING。pwm1 接 CHA_FAN1，pwm2 接 CPU_FAN。
# 每 2 秒读取 CPU Tctl。升温立即提速，降温限制每次减少的 PWM。两路各用一条曲线。
# DRY_RUN=1 只打印曲线。CURVE_TABLE=1 打印各温度下两路的目标值后退出。--full 供 systemd 在进程退出后兜底。
# 这两条曲线就是 fantui 的 auto 模式。fantui 切到手动时创建 $STATE/manual-pwmN,
# 本脚本跳过该路, 删掉标记后恢复跟随曲线。每轮更新 $STATE/heartbeat 供 fantui 判断服务在跑。
set -u
STATE=/run/fan-curve
INTERVAL=${INTERVAL:-2}
STEP_DOWN=${STEP_DOWN:-4}
DRY_RUN=${DRY_RUN:-0}
CHANNELS=(pwm2 pwm1)

# 毫摄氏度与 PWM(0-255)，分段线性插值，低于首点取首点，高于末点取末点。
# CPU_FAN: 35%、45%、55%、60%、70%、80%、100%。实测 Tctl 低于 70°C 时 60% 足够, 85°C 起应急全速。
CURVE_T_pwm2=(40000 50000 60000 70000 75000 80000 85000)
CURVE_P_pwm2=(89 115 140 153 179 204 255)
# CHA_FAN1: 30%、35%、45%、60%, 85°C 前封顶 60% (实测再高对 CPU 温度无明显效果), 90°C 应急全速。
CURVE_T_pwm1=(40000 50000 60000 70000 85000 90000)
CURVE_P_pwm1=(77 89 115 153 153 255)

find_hwmon() {
    local h
    for h in /sys/class/hwmon/hwmon*; do
        if [[ -r $h/name && $(<"$h/name") == "$1" ]]; then
            echo "$h"
            return 0
        fi
    done
    return 1
}

duty_for() {
    local ch=$1 t=$2 i n
    local -n T=CURVE_T_$ch P=CURVE_P_$ch
    n=${#T[@]}
    if (( t <= T[0] )); then echo "${P[0]}"; return; fi
    for (( i = 1; i < n; i++ )); do
        if (( t <= T[i] )); then
            echo $(( P[i-1] + (P[i] - P[i-1]) * (t - T[i-1]) / (T[i] - T[i-1]) ))
            return
        fi
    done
    echo "${P[n-1]}"
}

if [[ ${CURVE_TABLE:-0} == 1 ]]; then
    for t in 30 40 45 50 55 60 63 65 70 72 75 78 80 85; do
        printf "%3d°C" "$t"
        for ch in "${CHANNELS[@]}"; do
            d=$(duty_for "$ch" $(( t * 1000 )))
            printf "  %s=%3d (%3d%%)" "$ch" "$d" $(( d * 100 / 255 ))
        done
        echo
    done
    exit 0
fi

is_manual() { [[ -e $STATE/manual-$1 ]]; }

# 两路分别处理，单路失败也要尝试让另一路全速。手动接管的通道不动。
full_speed() {
    local ch failed=0
    [[ $DRY_RUN == 1 ]] && return 0
    for ch in "${CHANNELS[@]}"; do
        is_manual "$ch" && continue
        if ! { echo 1 > "$fan/${ch}_enable" && echo 255 > "$fan/$ch"; }; then
            echo "Cannot set $ch to full speed" >&2
            failed=1
        fi
    done
    return "$failed"
}

set_duty() {
    local ch=$1 duty=$2 mode actual
    read -r mode < "$fan/${ch}_enable" || return 1
    if [[ $mode != 1 ]]; then
        echo 1 > "$fan/${ch}_enable" || return 1
    fi
    read -r actual < "$fan/$ch" || return 1
    if [[ $actual != "$duty" ]]; then
        echo "$duty" > "$fan/$ch" || return 1
    fi
    return 0
}

fan=$(find_hwmon nct6798) || { echo "nct6798 not found" >&2; exit 1; }
if [[ ${1:-} == --full ]]; then full_speed; exit $?; fi
trap full_speed EXIT
trap 'exit 0' TERM INT
mkdir -p "$STATE" || exit 1
cpu=$(find_hwmon k10temp) || { echo "k10temp not found" >&2; exit 1; }
[[ $(<"$cpu/temp1_label") == Tctl ]] || { echo "Tctl not found" >&2; exit 1; }
echo "CPU_FAN + CHA_FAN1 on $fan, source $cpu/temp1_input (Tctl), every ${INTERVAL}s"

# 每路记录自己上一次的输出，降速限速按各自曲线计算。服务启动时从全速开始降；从手动切回时直接取曲线值。
declare -A cur=([pwm2]=255 [pwm1]=255)
while :; do
    if ! read -r t < "$cpu/temp1_input" || ! [[ $t =~ ^[1-9][0-9]*$ ]]; then
        echo "Tctl unreadable, setting both fans to full speed" >&2
        exit 1
    fi
    line="Tctl=$t"
    for ch in "${CHANNELS[@]}"; do
        if is_manual "$ch"; then
            cur[$ch]=0
            line+=" $ch=manual"
            continue
        fi
        want=$(duty_for "$ch" "$t") || exit 1
        next=$want
        if (( next < cur[$ch] - STEP_DOWN )); then next=$(( cur[$ch] - STEP_DOWN )); fi
        if [[ $DRY_RUN != 1 ]]; then
            set_duty "$ch" "$next" || exit 1
        fi
        cur[$ch]=$next
        line+=" $ch target=$want pwm=$next"
    done
    if [[ $DRY_RUN == 1 ]]; then
        echo "$line"
    else
        touch "$STATE/heartbeat" || exit 1
    fi
    sleep "$INTERVAL"
done
