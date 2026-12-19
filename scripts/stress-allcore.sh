#!/bin/bash
# 用法: ./stress-allcore.sh <日志文件>。32 线程满载 180 秒, 每 5 秒记录 Tctl/Tccd 与两路风扇, Tctl 到 90°C 自动停止。
set -u
log=$1
h=$(grep -l nct6798 /sys/class/hwmon/hwmon*/name | xargs dirname)
k=$(grep -l k10temp /sys/class/hwmon/hwmon*/name | xargs dirname)
stress-ng --cpu 32 --cpu-method matrixprod --timeout 180s --metrics-brief >"$log.stress" 2>&1 &
sp=$!
start=$(date +%s)
printf "%5s %6s %6s %6s %5s %6s %5s %6s\n" sec Tctl Tccd1 Tccd2 pwm2 fan2 pwm1 fan1 > "$log"
while kill -0 $sp 2>/dev/null; do
    t=$(cat $k/temp1_input)
    printf "%5d %6.1f %6.1f %6.1f %4d%% %6s %4d%% %6s\n" $(( $(date +%s) - start )) \
        $(echo "$t/1000; $(cat $k/temp3_input)/1000; $(cat $k/temp4_input)/1000" | bc -l) \
        $(( $(cat $h/pwm2) * 100 / 255 )) "$(cat $h/fan2_input)" $(( $(cat $h/pwm1) * 100 / 255 )) "$(cat $h/fan1_input)" >> "$log"
    if (( t >= 90000 )); then echo "ABORT: Tctl $t >= 90000" >> "$log"; kill $sp; break; fi
    sleep 5
done
wait $sp
echo "done rc=$?" >> "$log"
