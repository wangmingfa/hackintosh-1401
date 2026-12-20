# macOS 26 Tahoe 板载 Intel AX210 蓝牙修复

## 现象

从 macOS 15 Sequoia 升级到 macOS 26 Tahoe 后，拔掉外置 CSR8510 蓝牙 dongle，使用板载 Intel AX210 蓝牙（USB `8087:0032`）：

- 系统设置里打开蓝牙，过几秒自动关闭
- `system_profiler SPBluetoothDataType` 只显示占位控制器：`Chipset: BCM_4350C2`、`Address: NULL`、`State: Off`
- `nvram -p | grep -i bluetooth` 中 `bluetoothExternalDongleFailed` 变成 `%01`
- 日志反复出现：
  - `[bm3_usb] ... Can't obtain vendorID and productID -- try again`
  - `External Bluetooth dongle was not found -- setting chipset to default BCM_4350C2`
  - `[CBCrash] Transport layer initialization failed`
- `bluetoothd` 大约每 17 秒崩溃重启一次，崩溃报告为 `ExcUserFault_bluetoothd-*.ips`

## 原因

1. **Intel 蓝牙 kext 版本过旧，不支持 macOS 26 Tahoe**。
   原来的 `IntelBluetoothFirmware.kext`、`IntelBTPatcher.kext` 是 OpenIntelWireless 上游 2024 年发布的 **2.4.0**，插件声明支持的最高内核版本只到 Sequoia（macOS 15）。Tahoe 上虽然 `kmutil showloaded` 能看到它们已加载，但 Tahoe 需要的兼容补丁没有生效，`bluetoothd` 无法取得 Intel 控制器的 vendor/product ID，最终退回 `BCM_4350C2` 占位状态并不断崩溃。
2. **蓝牙 NVRAM 失败标记没有在启动时清理**。
   `config.plist` 的 `NVRAM → Add` 虽然写了 `bluetoothExternalDongleFailed = 00`，但 `NVRAM → Delete` 没有这两个键；一旦 macOS 把失败状态写成 `01`，就会残留到后续启动。

## 解决：升级到 lshbluesky 维护的 2.5.4

使用社区维护分支 [lshbluesky/IntelBluetoothFirmware](https://github.com/lshbluesky/IntelBluetoothFirmware/releases/tag/v2.5.4) 的 **2.5.4** 发布包（2026-12-05），其中 `IntelBluetoothFirmware.kext` 和 `IntelBTPatcher.kext` 都包含 macOS 26 Tahoe 兼容修改：

- `IntelBTPatcher` 增加了 Tahoe 内核版本识别与 26.5+ 的 USB 管道初始化兼容
- 包含新的 Intel 蓝牙固件，修复 Tahoe 上 BLE 设备发现/绑定问题
- 2.5.4 还允许蓝牙控制器进入 USB 空闲挂起

保留组件：

| kext | 版本 | 说明 |
|---|---|---|
| Lilu | 1.7.3 | 插件依赖 |
| BlueToolFixup | 2.7.2 | 继续保留，兼容 Monterey 以上第三方蓝牙 |
| IntelBTPatcher | 2.5.4 | 替换原来的 2.4.0 |
| IntelBluetoothFirmware | 2.5.4 | 替换原来的 2.4.0 |

> 这是 macOS 26 Tahoe 专用调整。macOS 15 Sequoia 的配置仍按 `machines/macpro7-1-i5-9400f-gtx1660ti/macos-15-sequoia/` 使用，不要混用。

同时修正 `config.plist` 的蓝牙 NVRAM 配置：

- `NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82`：
  - `bluetoothExternalDongleFailed` = `00`（Data，1 字节）
  - `bluetoothInternalControllerInfo` = 14 个 `00` 字节
- `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82`：加入
  - `bluetoothExternalDongleFailed`
  - `bluetoothInternalControllerInfo`

这样每次启动都会先清掉上次残留的失败状态，再由 OpenCore 写入 `00`。

## 安装

### 一键脚本

脚本路径：`shared/scripts/install-intel-bluetooth-tahoe.sh`。

```bash
cd /path/to/hackintosh-1401    # 换成你本机的仓库路径

# 默认读取 ~/Downloads/IntelBluetooth-2.5.4-RELEASE.zip，备份到 ~/EFI-backups
sudo ./shared/scripts/install-intel-bluetooth-tahoe.sh

# 压缩包或备份目录不在默认位置时：
sudo ZIP=/path/to/IntelBluetooth-2.5.4-RELEASE.zip \
     BACKUP_ROOT=/path/to/EFI-backups \
     ./shared/scripts/install-intel-bluetooth-tahoe.sh
```

脚本会：

1. 解压并检查 `IntelBluetoothFirmware.kext`、`IntelBTPatcher.kext` 的版本与 bundle ID；
2. 自动检测启动盘的 EFI 分区并挂载；
3. 把整个 `EFI/EFI` 备份到 `~/EFI-backups/EFI-<时间戳>/EFI`（可用 `BACKUP_ROOT` 覆盖）；
4. 替换 `EFI/OC/Kexts/IntelBluetoothFirmware.kext` 与 `IntelBTPatcher.kext`；
5. 在 `config.plist` 中启用这两个 kext、停用可能存在的 `IntelBluetoothInjector.kext`，修正蓝牙 NVRAM `Add` 和 `Delete`；
6. `plutil -lint` 校验 `config.plist`。

执行后**重启**。

### 手动安装

1. 从 https://github.com/lshbluesky/IntelBluetoothFirmware/releases/tag/v2.5.4 下载 `IntelBluetooth-2.5.4-RELEASE.zip`；
2. 解压后把 `IntelBluetoothFirmware.kext`、`IntelBTPatcher.kext` 复制到 `EFI/OC/Kexts/`，覆盖旧目录；
3. 确认 `config.plist → Kernel → Add` 中顺序为：`Lilu` → `BlueToolFixup` → `IntelBTPatcher` → `IntelBluetoothFirmware` → 其余；
4. 按上面的 NVRAM 表格补齐 `Add` 与 `Delete`；
5. 校验 `plutil -lint /Volumes/EFI/EFI/OC/config.plist` 后重启。

## 验证

```bash
# 1. kext 版本应为 2.5.4，BlueToolFixup 为 2.7.2
kmutil showloaded | grep -iE 'IntelBluetoothFirmware|IntelBTPatcher|BlueToolFixup'

# 2. 失败标记应为 00，且两个变量存在
nvram -p | grep -i bluetooth

# 3. 控制器应为真实地址、State On，不再是 BCM_4350C2 / NULL
system_profiler SPBluetoothDataType | head -25
```

本机重启后实测：

- `IntelBluetoothFirmware 2.5.4`、`IntelBTPatcher 2.5.4`、`BlueToolFixup 2.7.2` 均已加载
- 系统设置中蓝牙开关保持打开，能正常扫描到附近设备
- 不再出现 `Transport layer initialization failed` 或 `bluetoothd` 崩溃循环

## 回滚

安装脚本会把安装前的完整 EFI 备份到 `~/EFI-backups/EFI-<时间戳>/EFI`（或自定义的 `BACKUP_ROOT`）。恢复旧配置：

```bash
sudo diskutil mount diskXsY    # 换成启动盘 EFI 分区
sudo rm -rf /Volumes/EFI/EFI.old
sudo mv /Volumes/EFI/EFI /Volumes/EFI/EFI.old
sudo cp -R /path/to/EFI-backups/EFI-<时间戳>/EFI /Volumes/EFI/EFI
```

也可以把外置 CSR8510 dongle 插回去，临时恢复蓝牙后再排查。