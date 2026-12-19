#!/bin/bash
# lab5900 / Ryzen 9 5900XT。限制所有核心最高频率, 由 cpu-maxfreq.service 开机调用。
# 实测半核满载: 4.2GHz 比不限频率吞吐少约 4%, Tctl 低约 10°C。
# apply 写入 MAX_KHZ 并逐个核对; restore 恢复为 cpuinfo_max_freq。内核异步应用新值, 读回最多等 2 秒。
set -u
MAX_KHZ=${MAX_KHZ:-4200000}
shopt -s nullglob
policies=(/sys/devices/system/cpu/cpufreq/policy*)
(( ${#policies[@]} )) || { echo "no cpufreq policies" >&2; exit 1; }
failed=0
for p in "${policies[@]}"; do
    case ${1:-apply} in
        apply) want=$MAX_KHZ ;;
        restore) want=$(<"$p/cpuinfo_max_freq") ;;
        *) echo "usage: $0 [apply|restore]" >&2; exit 2 ;;
    esac
    echo "$want" > "$p/scaling_max_freq" 2>/dev/null
    for _ in {1..20}; do
        got=$(<"$p/scaling_max_freq")
        [[ $got == "$want" ]] && break
        sleep 0.1
    done
    if [[ $got != "$want" ]]; then
        echo "${p##*/}: scaling_max_freq=$got, want $want" >&2
        failed=1
    fi
done
echo "${1:-apply}: ${#policies[@]} policies, scaling_max_freq=$(sort -u "${policies[@]/%//scaling_max_freq}" | tr '\n' ' ')"
exit "$failed"
