# 开机 Wi‑Fi 列表为空自愈脚本（wifi-boot-fix）

## 解决什么问题

本机（`macpro7-1-i5-9400f-gtx1660ti`）用 `ForbiddenItlwm 0.7.0` 驱动 Intel AX210（`8086:2725`）。冷启动后偶发：

- Wi‑Fi 开关是**开着**的，但菜单里搜不到任何网络；
- 手动把 Wi‑Fi 关掉再打开一次，立刻恢复正常（能搜到几十个网络）。

这是驱动的初始化时序问题（上游 issue #20：固件加载了，但开机时没走到 `ALIVE` 状态），不是网卡或路由器故障。这个脚本在开机后自动做一次“关 → 开 Wi‑Fi”并复查，把这个毛病兜底掉。

## 脚本做了什么

1. 开机后**延迟 10 秒**启动；
2. 等待 `en0` 接口就绪（每 2 秒查一次，最多约 30 秒）；超时则跳过退出；
3. 如果 Wi‑Fi **当前是关闭状态**，直接跳过，**不会擅自打开**；
4. 如果 Wi‑Fi 是开启状态，用 `system_profiler SPAirPortDataType` 统计可见网络条目（`PHY Mode:` 的行数），数量为 0 判定为异常；
5. 异常时循环执行：**关闭 Wi‑Fi → 等 3 秒 → 打开 Wi‑Fi → 等 6 秒 → 再检测**；
6. **最多循环 3 次**（`WIFI_FIX_RETRIES`），恢复正常立即退出，到上限仍未恢复也停止，不会死循环；
7. 每次检测和修复都写入 `/var/log/wifi-boot-fix.log`。

## 文件清单

| 文件（仓库内） | 安装后位置 | 作用 |
|---|---|---|
| `shared/scripts/wifi-boot-fix.sh` | `/usr/local/sbin/wifi-boot-fix.sh` | 检测 + 修复主脚本 |
| `shared/scripts/com.wmf.wifi-boot-fix.plist` | `/Library/LaunchDaemons/com.wmf.wifi-boot-fix.plist` | LaunchDaemon 配置（开机 `RunAtLoad` 跑一次） |
| `shared/scripts/install-wifi-boot-fix.sh` | `/usr/local/sbin/install-wifi-boot-fix.sh` | 安装并加载 LaunchDaemon |
| `shared/scripts/uninstall-wifi-boot-fix.sh` | 不需要安装，仓库里直接跑 | 停止并清理已安装的服务、配置、脚本（可选删日志） |
| `shared/docs/wifi-boot-fix.md` | — | 本说明 |

> LaunchDaemon 每次开机以 root 身份跑一次脚本后退出（`KeepAlive=false`），不常驻、不轮询。

## 安装

```bash
cd /path/to/hackintosh-1401    # 换成你本机的仓库路径
sudo ./shared/scripts/install-wifi-boot-fix.sh
```

安装脚本会：

1. 把 `wifi-boot-fix.sh` 装到 `/usr/local/sbin/wifi-boot-fix.sh`（755）；
2. 把 plist 装到 `/Library/LaunchDaemons/com.wmf.wifi-boot-fix.plist`（644，root:wheel）；
3. `launchctl bootout` 旧实例（如果之前装过）→ `bootstrap` 加载新配置 → `enable`；
4. 输出「已安装并加载：com.wmf.wifi-boot-fix」。

重复执行即可**升级**到仓库里的最新脚本（幂等）。

## 安装后验证

```bash
# 1) 服务是否已加载（应能看到 com.wmf.wifi-boot-fix 的详情，而不是 "Could not find service"）
launchctl print system/com.wmf.wifi-boot-fix | head -20

# 2) 文件是否就位
ls -l /Library/LaunchDaemons/com.wmf.wifi-boot-fix.plist /usr/local/sbin/wifi-boot-fix.sh

# 3) 手动触发一次（不用等重启），脚本会延迟 10 秒后开始跑
sudo launchctl kickstart -k system/com.wmf.wifi-boot-fix

# 4) 看日志（约 15 秒后再看）
tail -n 20 /var/log/wifi-boot-fix.log
```

正常时的日志长这样：

```
2026-12-16 11:30:12 [wifi-boot-fix] 检测结果：可见 Wi-Fi 网络条目数 = 40
2026-12-16 11:30:12 [wifi-boot-fix] 启动检测正常，无需修复。
```

异常并修复成功时长这样：

```
2026-12-16 08:26:45 [wifi-boot-fix] 检测结果：可见 Wi-Fi 网络条目数 = 0
2026-12-16 08:26:45 [wifi-boot-fix] 第 1/3 次修复：关闭 Wi-Fi
2026-12-16 08:26:48 [wifi-boot-fix] 第 1/3 次修复：打开 Wi-Fi
2026-12-16 08:26:54 [wifi-boot-fix] 检测结果：可见 Wi-Fi 网络条目数 = 72
2026-12-16 08:26:54 [wifi-boot-fix] 第 1 次修复后 Wi-Fi 已恢复正常。
```

Wi‑Fi 本来就是关的时：

```
2026-12-16 11:30:12 [wifi-boot-fix] Wi-Fi 当前不是开启状态（en0: Off），跳过检测。
```

## 不安装也能手动用

```bash
cd /path/to/hackintosh-1401    # 换成你本机的仓库路径

# 只检测当前是否正常（立刻执行，不延迟、不修复）；正常退出码 0，异常退出码 1
./shared/scripts/wifi-boot-fix.sh --check-only

# 演练：走完整流程但不会真的关/开 Wi‑Fi，只把要执行的命令写进日志
./shared/scripts/wifi-boot-fix.sh --dry-run
```

`--dry-run` 下如果当前正常会直接退出；如果异常，会按 3 次循环模拟（每轮仍有 3+6 秒等待），并把 `[dry-run] networksetup -setairportpower en0 off/on` 写进日志。

## 可调参数

| 变量 | 默认值 | 说明 |
|---|---|---|
| `WIFI_FIX_IFACE` | `en0` | 无线网卡对应的网络接口 |
| `WIFI_FIX_RETRIES` | `3` | 最多关闭/打开循环次数 |
| `WIFI_FIX_LOG` | `/var/log/wifi-boot-fix.log` | 日志路径 |

手动跑脚本时直接带环境变量即可，例如：

```bash
WIFI_FIX_RETRIES=5 WIFI_FIX_LOG=/tmp/wifi-fix.log ./shared/scripts/wifi-boot-fix.sh --check-only
```

要让**开机自动运行**也用自定义值：编辑 `com.wmf.wifi-boot-fix.plist`，在 `<dict>` 里加一段 `EnvironmentVariables`，然后重新执行 `sudo ./shared/scripts/install-wifi-boot-fix.sh`：

```xml
  <key>EnvironmentVariables</key>
  <dict>
    <key>WIFI_FIX_IFACE</key>
    <string>en0</string>
    <key>WIFI_FIX_RETRIES</key>
    <string>3</string>
  </dict>
```

固定时延（想改就改 `wifi-boot-fix.sh` 里的 `sleep`）：开机延迟 10 秒、接口等待最长约 30 秒、关闭后等 3 秒、打开后等 6 秒。

## 卸载

```bash
cd /path/to/hackintosh-1401    # 换成你本机的仓库路径
sudo ./shared/scripts/uninstall-wifi-boot-fix.sh
```

卸载脚本会依次：

1. 若服务已加载，`launchctl bootout system/com.wmf.wifi-boot-fix` 停止并移除；
2. 删除 `/Library/LaunchDaemons/com.wmf.wifi-boot-fix.plist`；
3. 删除 `/usr/local/sbin/wifi-boot-fix.sh`；
4. 日志默认保留，加 `--purge-logs` 才会一并删除 `/var/log/wifi-boot-fix.log` 和 `/var/log/wifi-boot-fix.err.log`。

```bash
# 连日志一起清掉
sudo ./shared/scripts/uninstall-wifi-boot-fix.sh --purge-logs

# 查看帮助
./shared/scripts/uninstall-wifi-boot-fix.sh --help
```

重复执行是安全的（没装过会提示“没有需要卸载的内容”）。

### 卸载后确认

```bash
# 应提示找不到服务
launchctl print system/com.wmf.wifi-boot-fix

# 两个文件都应不存在
ls -l /Library/LaunchDaemons/com.wmf.wifi-boot-fix.plist /usr/local/sbin/wifi-boot-fix.sh
```

### 手动卸载（脚本不在手边时的等价命令）

```bash
sudo launchctl bootout system/com.wmf.wifi-boot-fix 2>/dev/null
sudo rm -f /Library/LaunchDaemons/com.wmf.wifi-boot-fix.plist
sudo rm -f /usr/local/sbin/wifi-boot-fix.sh
# 可选：删日志
sudo rm -f /var/log/wifi-boot-fix.log /var/log/wifi-boot-fix.err.log
```

## 注意事项

- 只处理「开机后 Wi‑Fi 开着但列表为空」这一种症状；如果 Wi‑Fi 本来就是关的，脚本不会替你打开。
- 判定依据是扫描到的网络条目数 > 0。如果开机时周围**确实一个 Wi‑Fi 都没有**（比如路由器全关了），会被当成异常空转 3 次，约半分钟后退出，无副作用。
- 只针对 `en0`，不影响有线和蓝牙。
- 这是兜底脚本，不替代升级驱动。上游 `ForbiddenItlwm 0.7.0-beta.4` 并未明确修复此问题，升级后观察是否还需要本脚本。
- 日志在 `/var/log/`，不要提交进仓库；真正出问题需要反馈上游时，把日志里对应时间段的记录贴到 issue 即可。