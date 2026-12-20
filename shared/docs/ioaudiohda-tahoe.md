# macOS 26 Tahoe 板载声卡修复：IOAudioHDA

## 现象

从 macOS 15 Sequoia 升级到 macOS 26 Tahoe 后：

- 菜单栏音量图标变灰，显示“未找到音频输出设备”
- `system_profiler SPAudioDataType` 的 `Devices` 为空
- `kmutil showloaded | grep -i AppleHDA` 没有结果
- 实际 `AppleALC 1.9.9` 已加载，`layout-id=5` 也存在，但无声

## 原因

**macOS 26 Tahoe 移除了系统自带的 `AppleHDA.kext`**。`AppleALC` 只是给 `AppleHDA` 打补丁的 Lilu 插件，本身不驱动声卡；`AppleHDA` 不存在后，`AppleALC` + `layout-id` 全部失效。这是 macOS 26 黑苹果板载模拟音频的普遍变化，不是 config 改坏了。

## 解决：IOAudioHDA

[IOAudioHDA](https://github.com/chris1111/IOAudioHDA) 是一个独立 kext，直接驱动 Intel HDA 控制器和 codec，从 codec 的 widget graph 自动解析输出/输入路径：

- 不需要 `AppleHDA`、`AppleALC` 或 `layout-id`
- 不需要改 SIP（本机原本已有 `csr-active-config`，此方案不再额外放宽）
- 不需要修改 `/System` 或 `/Library/Extensions`，直接从 OpenCore EFI 注入
- 加 `-iahdaoff` 启动参数即可临时禁用，删除 EFI 中的条目可完全回滚
- **不能与 AppleALC / VoodooHDA 同时启用**

本机使用版本：`IOAudioHDA 1.0.8`（`com.chris1111.IOAudioHDA`），发布包 `IOAudioHDA-1.0.8.zip`。

## 安装

### 一键脚本

脚本路径：`shared/scripts/install-ioaudiohda-tahoe.sh`。

```bash
cd /path/to/hackintosh-1401    # 换成你本机的仓库路径

# 默认读取 ~/Downloads/IOAudioHDA-1.0.8.zip，备份到 ~/EFI-backups
sudo ./shared/scripts/install-ioaudiohda-tahoe.sh

# 压缩包或备份目录不在默认位置时：
sudo ZIP=/path/to/IOAudioHDA-1.0.8.zip \
     BACKUP_ROOT=/path/to/EFI-backups \
     ./shared/scripts/install-ioaudiohda-tahoe.sh
```

脚本会：

1. 解压并校验 `IOAudioHDA.kext` 的版本和 bundle ID；
2. 自动检测启动盘的 EFI 分区并挂载；
3. 把整个 `EFI/EFI` 备份到 `~/EFI-backups/EFI-<时间戳>/EFI`（可用 `BACKUP_ROOT` 覆盖）；
4. 复制 `IOAudioHDA.kext` 到 `EFI/OC/Kexts/`；
5. 在 `config.plist` 中：停用 `AppleALC.kext`（保留文件便于回滚），新增并启用 `IOAudioHDA.kext`；
6. `plutil -lint` 校验 `config.plist`。

执行后**重启**。

### 手动安装

1. 从 https://github.com/chris1111/IOAudioHDA/releases 下载 `IOAudioHDA-1.0.8.zip`，解压出 `IOAudioHDA.kext`；
2. 放入 `EFI/OC/Kexts/IOAudioHDA.kext`；
3. 在 `config.plist → Kernel → Add` 中把 `AppleALC.kext` 的 `Enabled` 设为 `false`，新增一条：

   | 字段 | 值 |
   |---|---|
   | Arch | `Any` |
   | BundlePath | `IOAudioHDA.kext` |
   | Comment | `IOAudioHDA 1.0.8 Tahoe` |
   | Enabled | `true` |
   | ExecutablePath | `Contents/MacOS/IOAudioHDA` |
   | MaxKernel / MinKernel | 空 |
   | PlistPath | `Contents/Info.plist` |

4. 校验 `plutil -lint /Volumes/EFI/EFI/OC/config.plist` 后重启。

> 本机 `DeviceProperties → PciRoot(0x0)/Pci(0x1f,0x3) → layout-id=5` 仍然保留，但 IOAudioHDA 不依赖它，留着无害。

## 验证

```bash
# 1. 驱动已加载
kmutil showloaded | grep -i IOAudioHDA

# 2. 驱动状态（应看到 engine-active / grafted）
ioreg -l | grep -i IOAudioHDA | head -20

# 3. 系统已识别输出设备
system_profiler SPAudioDataType
```

本机重启后实测：

- `kmutil showloaded`：`com.chris1111.IOAudioHDA (1.0.8)` 已加载
- `IOAudioHDAFamily = "macOS IOAudioFamily (grafted)"`
- `SPAudioDataType` 出现 Realtek 声卡的 `Line Out (Green / Black / Orange / Grey)` 和 `External Microphone`
- `Line Out (Green)` 为默认输出，主板后置绿色插孔接外置音箱有声
- 显示的 NVIDIA `HDMI` 输出也由 IOAudioHDA 识别

## 回滚

安装脚本会把安装前的完整 EFI 备份到 `~/EFI-backups/EFI-<时间戳>/EFI`（或自定义的 `BACKUP_ROOT`）。恢复旧配置：

```bash
sudo diskutil mount diskXsY    # 换成启动盘 EFI 分区
sudo rm -rf /Volumes/EFI/EFI.old
sudo mv /Volumes/EFI/EFI /Volumes/EFI/EFI.old
sudo cp -R /path/to/EFI-backups/EFI-<时间戳>/EFI /Volumes/EFI/EFI
```

或者只改 `config.plist`：把 `IOAudioHDA.kext` 的 `Enabled` 设为 `false`、`AppleALC.kext` 设为 `true`（但 macOS 26 没有 AppleHDA，回到无声状态）。

## 按系统版本选择配置

本机的 config 按 macOS 版本分开存放：

- macOS 15 Sequoia：`machines/macpro7-1-i5-9400f-gtx1660ti/macos-15-sequoia/config.plist`（AppleALC 启用，IOAudioHDA 不加载）
- macOS 26 Tahoe：`machines/macpro7-1-i5-9400f-gtx1660ti/macos-26-tahoe/config.plist`（AppleALC 禁用，IOAudioHDA 启用）

不要把 Tahoe 的音频配置直接拿到 Sequoia 用，也不要拿 Sequoia 配置在 Tahoe 上排障。