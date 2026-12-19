# lab5900-cooling

lab5900（AMD Ryzen 9 5900XT + ASUS ROG STRIX X570-E GAMING，Linux）的散热配置：

- **CPU 频率上限 4.2 GHz**：开机自动设置。
- **风扇曲线**：CPU_FAN 和 CHA_FAN1 各一条，跟随 CPU Tctl 温度。
- **fantui**：终端里查看温度、CPU 负载和风扇，也可以手动调速。

为什么这样配置，以及全部测试数据，见 [调查记录](docs/investigation.md)。

> 这些文件按这台机器的硬件写死：nct6798 的 `pwm1` 是 CHA_FAN1，`pwm2` 是 CPU_FAN，温度源是 `k10temp` 的 Tctl。其他机器不要直接安装。

## 文件

| 路径 | 安装到 | 作用 |
|---|---|---|
| `bin/fantui` | `/usr/local/bin/fantui` | 温度、负载、风扇监控与手动调速（Python curses） |
| `sbin/cha-fan-curve.sh` | `/usr/local/sbin/` | 风扇曲线服务的主程序 |
| `sbin/cpu-maxfreq.sh` | `/usr/local/sbin/` | 设置或恢复所有核心的 `scaling_max_freq` |
| `systemd/cha-fan-curve.service` | `/etc/systemd/system/` | 开机运行风扇曲线，退出时风扇全速 |
| `systemd/cpu-maxfreq.service` | `/etc/systemd/system/` | 开机设置频率上限，stop 时恢复 |
| `modules-load.d/nct6775.conf` | `/etc/modules-load.d/` | 开机加载 nct6775 风扇芯片驱动 |
| `scripts/stress-allcore.sh` | — | 全核压测并记录温度和风扇 |
| `scripts/stress-halfcore.sh` | — | CCD0 半核压测并记录温度、频率、功耗（需要 root） |
| `data/` | — | 2026-12-19 的原始测试记录 |
| `docs/investigation.md` | — | 调查过程与结论 |

## 安装

```bash
sudo ./install.sh
```

脚本会复制上面的文件，加载 `nct6775`，然后启用并（重新）启动两个服务。风扇曲线服务重启时，两路风扇会先全速，再逐步降到曲线值，约 1 分钟。

## 使用

### fantui

```bash
sudo fantui    # 不用 sudo 只能看，不能调
```

| 按键 | 作用 |
|---|---|
| `↑` `↓` | 选择风扇 |
| `←` `→` | 转速 −5% / +5%（切到手动） |
| `1`–`9`、`0` | 转速 10%–90%、100%（切到手动） |
| `m` | 切到手动，保持当前转速 |
| `a` | 回到 auto（跟随曲线） |
| `K` | 退出时保留手动设置 |
| `q` | 退出；没按过 `K` 时，手动的风扇回到 auto |

CPU_FAN 手动时最低 20%。模式一栏：`auto` 表示跟随曲线，`MANUAL` 表示手动，`BIOS` 表示曲线服务没在运行、交给了 BIOS。

### 风扇曲线

```bash
CURVE_TABLE=1 /usr/local/sbin/cha-fan-curve.sh    # 打印各温度下两路的目标值，不碰风扇
journalctl -u cha-fan-curve
```

修改曲线：改 `sbin/cha-fan-curve.sh` 开头的 `CURVE_T_pwmN` / `CURVE_P_pwmN`（温度单位是毫摄氏度，PWM 范围 0–255），重新安装或 `sudo systemctl restart cha-fan-curve`。

### 频率上限

```bash
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq   # 应为 4200000
sudo systemctl stop cpu-maxfreq                             # 暂时取消限制
sudo systemctl disable --now cpu-maxfreq                    # 不再使用
```

修改上限：改 `sbin/cpu-maxfreq.sh` 里的 `MAX_KHZ` 默认值，重新安装或 `sudo systemctl restart cpu-maxfreq`。
