# macOS 26 (Tahoe) 升级后 Wi‑Fi 修复记录

本文记录本机（`macpro7-1-i5-9400f-gtx1660ti`）升级到 **macOS 26.7.4 (25G429)** 后 Wi‑Fi 失效的原因、修复方式和验证结果。

## 现象与原因

- 升级到 macOS 26 后，系统设置里没有可用的 Wi‑Fi 硬件，`kmutil showloaded | grep -iE "forbidden|itlwm"` 为空。
- 原因：原来给 Sequoia 用的 `ForbiddenItlwm 0.7.0-beta.2`（bundle ID `org.forbiddenitlwm.ForbiddenItlwm`）不能在新系统上加载；macOS 26 Tahoe 需要新的 Tahoe 构建。
- 修复：把 EFI 里的 `ForbiddenItlwm.kext` 换成官方 **`ForbiddenItlwm-0.8.0-alpha.1-Tahoe`**（版本 `0.8.0`，bundle ID `com.retropineaple.ForbiddenItlwm`，x86_64）。

官方发布页：<https://github.com/retropineaple/ForbiddenItlwm/releases>

> 注意：不要下载成 Sequoia 包；`0.8.0-alpha.1` 的 Tahoe 构建明确加入了 macOS 26.7.4 (25G429) 支持。

## OpenCore 配置

`Kernel → Add` 中保持原路径条目即可（BundlePath 不变，bundle ID 变化不影响 OpenCore 注入）：

| 字段 | 值 |
|---|---|
| BundlePath | `ForbiddenItlwm.kext` |
| Enabled | `true` |
| Arch | `Any` |
| ExecutablePath | `Contents/MacOS/ForbiddenItlwm` |
| PlistPath | `Contents/Info.plist` |
| MaxKernel / MinKernel | 留空 |

同时保持 `itlwm.kext` 的 `Enabled=false`，两者互斥，不能同时启用。

## 安装脚本

仓库内脚本：`shared/scripts/install-forbidden-itlwm-tahoe.sh`

脚本会依次完成：

1. 解压并校验 `ForbiddenItlwm-0.8.0-alpha.1-Tahoe.zip` 中的 `ForbiddenItlwm.kext`（版本与 bundle ID 校验）；
2. 挂载 macOS 的 EFI 分区（本机 `disk1s1`）；
3. 把整个 `EFI/EFI` 备份到 `/Volumes/Data/AppData/EFI-backups/EFI-<时间戳>/EFI`；
4. 替换 `/Volumes/EFI/EFI/OC/Kexts/ForbiddenItlwm.kext`；
5. 校验并确保 `config.plist` 中 `ForbiddenItlwm.kext` 启用、旧 `itlwm.kext` 禁用；
6. `plutil -lint` 校验 `config.plist`。

### 使用方法

把压缩包放到 `/Volumes/Share/黑苹果/ForbiddenItlwm-0.8.0-alpha.1-Tahoe.zip`，然后执行：

```bash
sudo /Volumes/Data/Projects/hackintosh-1401/shared/scripts/install-forbidden-itlwm-tahoe.sh
```

> 若脚本是从 Share 目录运行时，需要保证脚本里的 `ZIP` 路径与你实际压缩包位置一致。

完成后**重启**。

## 验证

```bash
sw_vers
# 期望：ProductVersion 26.7.4，BuildVersion 25G429

kmutil showloaded | grep -iE "forbidden|itlwm"
# 期望看到：com.retropineaple.ForbiddenItlwm (0.8.0)

system_profiler SPAirPortDataType | grep -E "Card Type|Firmware Version|Status"
# 期望：Status: Connected（连接可用网络后）
```

2026-12-20 已在本机重启验证通过，Wi‑Fi 恢复正常。

## 回滚

脚本执行前的完整 EFI 备份位于：

```
/Volumes/Data/AppData/EFI-backups/EFI-20261220-091759/EFI
```

需要回滚时挂载 EFI 后覆盖回原 EFI 即可（回滚后 macOS 26 上 Wi‑Fi 会恢复为不可用状态，仅用于排障）。

## 补充：蓝牙/AirDrop 组件

同批发布的 `BTLEAdvFixup-0.9.14-Tahoe.zip` 用于 AirDrop / 接力 / Instant Hotspot 等蓝牙相关功能，**不是 Wi‑Fi 必需组件**。更新它之前先确认 EFI 里本来就有 `BTLEAdvFixup.kext`，并按仓库中对应版本管理流程备份后再替换。