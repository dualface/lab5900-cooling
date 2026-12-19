#!/bin/bash
# 用法: sudo ./stress-halfcore.sh <日志文件>。CCD0 (CPU 0-7,16-23) 16 线程满载 180 秒, 每 5 秒记录 Tctl/Tccd1/频率/封装功耗/风扇, Tctl 到 90°C 自动停止。读 RAPL 功耗需要 root。
set -u
log=$1
h=$(grep -l nct6798 /sys/class/hwmon/hwmon*/name | xargs dirname)
k=$(grep -l k10temp /sys/class/hwmon/hwmon*/name | xargs dirname)
e=/sys/class/powercap/intel-rapl:0/energy_uj
taskset -c 0-7,16-23 stress-ng --cpu 16 --taskset 0-7,16-23 --cpu-method matrixprod --timeout 180s --metrics-brief >"$log.stress" 2>&1 &
sp=$!
start=$(date +%s)
printf "%5s %6s %6s %6s %6s %5s %6s %5s %6s\n" sec Tctl Tccd1 MHz W pwm2 fan2 pwm1 fan1 > "$log"
e0=$(cat $e); t0=$(date +%s%N)
while kill -0 $sp 2>/dev/null; do
    sleep 5
    e1=$(cat $e); t1=$(date +%s%N)
    w=$(( (e1 - e0) * 1000 / (t1 - t0) )); e0=$e1; t0=$t1
    mhz=$(cat /sys/devices/system/cpu/cpu{0..7}/cpufreq/scaling_cur_freq /sys/devices/system/cpu/cpu{16..23}/cpufreq/scaling_cur_freq | awk '{s+=$1} END{print int(s/NR/1000)}')
    t=$(cat $k/temp1_input)
    printf "%5d %6.1f %6.1f %6d %6d %4d%% %6s %4d%% %6s\n" $(( $(date +%s) - start )) \
        $(echo "$t/1000; $(cat $k/temp3_input)/1000" | bc -l) "$mhz" "$w" \
        $(( $(cat $h/pwm2) * 100 / 255 )) "$(cat $h/fan2_input)" $(( $(cat $h/pwm1) * 100 / 255 )) "$(cat $h/fan1_input)" >> "$log"
    if (( t >= 90000 )); then echo "ABORT: Tctl $t >= 90000" >> "$log"; kill $sp; break; fi
done
wait $sp
echo "done rc=$?" >> "$log"
