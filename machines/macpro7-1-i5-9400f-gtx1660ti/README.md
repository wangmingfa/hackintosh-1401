# wmf的Mac Pro（i5-9400F / MacPro7,1 伪装）

台式黑苹果，台式机主板 + 独立显卡方案。

## 先选对系统版本的配置

同一台机器在不同 macOS 版本上需要的配置不同，已按系统版本拆开：

| 系统版本 | 配置目录 | 音频 | Wi‑Fi kext | 蓝牙 | 状态 / 验证 |
|---|---|---|---|---|---|
| macOS 15 Sequoia 15.8.3 (24H241) | [`macos-15-sequoia/`](macos-15-sequoia/) | AppleALC 1.9.9 + `layout-id=5` | ForbiddenItlwm 0.7.0-beta.2 (Sequoia) | Intel 2.4.0 + 外置 CSR8510 dongle | 稳定，2026-12-07 验证 |
| macOS 26 Tahoe 26.7.4 (25G429) | [`macos-26-tahoe/`](macos-26-tahoe/) | IOAudioHDA 1.0.8（AppleALC 禁用） | ForbiddenItlwm 0.8.0-alpha.1 (Tahoe) | Intel 2.5.4（lshbluesky，板载 AX210） | 稳定，2026-12-20 验证 |

- 不区分系统版本的公共文件放在 [`common/`](common/)：`acpi/`（SSDT）和 `docs/OpenCore维护手册.md`。
- **不要混用两个系统目录的 `config.plist` 或 kext 清单**。macOS 26 移除了 `AppleHDA`，AppleALC 在 Tahoe 上无法工作；macOS 15 则不需要 IOAudioHDA。蓝牙同理：Tahoe 的板载 AX210 需要 lshbluesky 2.5.4，旧的 2.4.0 只能用于 Sequoia 配置。

## 硬件

| 部件 | 型号 | 说明 |
|---|---|---|
| CPU | Intel i5-9400F | 六核六线程，无核显 |
| 主板 | 技嘉 B365 HD3 | LGA1151 / B365 芯片组 |
| 显卡 | NVIDIA GTX 1660 Ti 6GB | 走 `NullMoth` 驱动（NVIDIA Web Driver 时代的兼容补丁） |
| 内存 | 32GB | |
| 系统盘 | WDC WDS120G2G0A 120G SSD | `disk1s1` 为 ESP（卷标 `EFI`，装 OC），`disk1s3` 为 macOS APFS 容器 |
| 数据盘 | TOSHIBA DT01ACA100 1TB | HFS+，卷名 `Data`，`~/Downloads`、`~/Documents`、`~/Pictures`、`~/Movies`、`~/Music` 软链至此 |
| 有线网卡 | Realtek RTL8111 | `RealtekRTL8111.kext` 2.4.2 |
| 无线网卡 | Intel AX210（`8086:2725`） | 两个系统版本均用 `ForbiddenItlwm`，版本见上表 |
| 蓝牙 | 板载 Intel AX210 蓝牙（USB `8087:0032`），可选外置 CSR8510 A10 dongle（`0a12:0001`） | macOS 26 已用 `IntelBluetoothFirmware/IntelBTPatcher 2.5.4`（lshbluesky）驱动板载 AX210，不需要插 dongle；macOS 15 配置仍按 2.4.0 + 外置 dongle 验证 |
| 维护盘 | U 盘 MiniKing 32G，卷标 `1401` | 含完整 EFI + 维护手册，所有机器共用 |

## 当前软件（macOS 26 Tahoe）

| 项 | 值 |
|---|---|
| macOS | 26.7.4（25G429）Tahoe |
| OpenCore | DBG-109-2026-10-21（调试版） |
| SMBIOS | MacPro7,1（伪装，序列号已脱敏） |
| SIP / AMFI | `csr-active-config = C%0a%00%00`，AMFI 由 `AMFIPass` + boot-args 放开 |
| 启动参数 | 见下方 `boot-args` 原文 |

```
-v debug=0x100 keepsyms=1 nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0 gfxrst=4 nvrmsettle=10000 nvfbhidpi=1
```

## 关键配置点

- **OC 在硬盘 ESP（`disk1s1`）**，卷标 `EFI`。Windows 的 EFI 已删除，避免抢启动项。
- **`PickerMode=External` + `ScanPolicy=0` + `AllowSetDefault=true` + `Timeout=5` + `HideAuxiliary=false`**：直接进 OC 选择界面，能看到所有卷。
- **引导主题**：OpenCanopy 使用 `Blackosx\BsxDarkFenceBlue1`（`PickerVariant=Blackosx\BsxDarkFenceBlue1`，`PickerAttributes=17`），Windows/macOS/Recovery/工具图标区分明显；安装与回滚见 [`shared/docs/opencore-theme.md`](../../shared/docs/opencore-theme.md)。
- **双 `NO NAME` 已解决**：原是两个 FAT 卷（Fedora ESP、U 盘 BPB 卷标）没名字，已分别改名为 `FEDORA`、`1401`。
- **OpenCore 自身通用条目已隐藏**：`disk1s1`（`EFI` 卷）的 `EFI/Boot/` 下有 `.contentVisibility = Disabled` 和 `.contentFlavour = OpenCore`，否则 OpenCore 0.8.8+ 会把 `BOOTx64.EFI` 当成外部通用项显示成 `NO NAME`；检查/修复用 [`shared/scripts/fix-opencore-picker-ghost.sh`](../../shared/scripts/fix-opencore-picker-ghost.sh)，说明见 [`shared/docs/opencore-picker-ghost.md`](../../shared/docs/opencore-picker-ghost.md)。
- **蓝牙走 NVRAM 注入**：`bluetoothExternalDongleFailed = <00>`、`bluetoothInternalControllerInfo = <14 字节全 0>`；macOS 26 配置同时在 `NVRAM → Delete` 里清理这两个键，防止残留 `01` 失败标记。Tahoe 还需把 `IntelBluetoothFirmware`、`IntelBTPatcher` 换成 lshbluesky 2.5.4，否则 `bluetoothd` 会每 17 秒崩溃一次。
- **`itlwm` 保持 `Enabled=false`**，只用 `ForbiddenItlwm`；两者不能同时开。macOS 15 用 `0.7.0-beta.2-Sequoia`，macOS 26 必须用 `0.8.0-alpha.1-Tahoe`，旧版在 Tahoe 上不会加载。
- **音频按系统版本区分**：macOS 15 由 `AppleALC + layout-id=5` 驱动；macOS 26 已移除 `AppleHDA`，改用 `IOAudioHDA 1.0.8` 并停用 `AppleALC`，两者不能同时启用。
- **kext 顺序不能乱**：见对应版本目录下的 `kexts/MANIFEST.md`，`Lilu` 必须第一，`VirtualSMC` 的传感器 kext 必须紧跟 `VirtualSMC`。

## 已知问题

1. **刷成 75Hz 会黑屏**。本机显示器 + NullMoth 组合下只有 60Hz 稳。恢复办法：另一台机器 SSH 进来，或用 `osascript` 通过 System Events 触发重启，别硬断电。
2. **Wi‑Fi 开关灰掉**：只装 `itlwm` 时出现，换 `ForbiddenItlwm` 后消失。
3. **标准目录（`~/Downloads` 等）改名必须 sudo**：即使给 App 开了"完全磁盘访问权限"也会 `Permission denied`，这是 macOS 对这几个目录的系统级保护，Finder 右键也不会出现重命名项。
4. **机械盘抹掉时被 `mds` 占用**报 `-69888`：先在磁盘工具里退出/关闭 Spotlight 索引再抹；NTFS 由 FSKit 挂载时 `mdutil -i off` 会报 `-400`，属正常现象。
5. **`diskutil mount disk1s1` 无 sudo 会失败**：ESP 挂载需要管理员权限。
6. **开机后 Wi‑Fi 开着但搜不到任何网络**：ForbiddenItlwm 0.7.0 时代冷启动初始化问题，手动关开一次 Wi‑Fi 即恢复；已提供开机自愈脚本兜底，安装/验证/卸载见 [`shared/docs/wifi-boot-fix.md`](../../shared/docs/wifi-boot-fix.md)。
7. **macOS 26 Tahoe Wi‑Fi 修复**：升级到 26.7.4 后需把 EFI 里的 ForbiddenItlwm 换成 `0.8.0-alpha.1-Tahoe`，详见 [`shared/docs/forbidden-itlwm-tahoe.md`](../../shared/docs/forbidden-itlwm-tahoe.md)。
8. **macOS 26 Tahoe 音频修复**：`AppleHDA.kext` 已被移除，改用 `IOAudioHDA 1.0.8` 恢复主板后置音频输出，详见 [`shared/docs/ioaudiohda-tahoe.md`](../../shared/docs/ioaudiohda-tahoe.md)。
9. **macOS 26 Tahoe 蓝牙修复**：上游 `IntelBluetoothFirmware/IntelBTPatcher 2.4.0` 不支持 Tahoe，会导致蓝牙开关打开几秒后自动关闭、系统只显示 `BCM_4350C2 / Address NULL`。已替换为 lshbluesky 2.5.4 并补齐 NVRAM Delete 配置，详见 [`shared/docs/intel-bluetooth-tahoe.md`](../../shared/docs/intel-bluetooth-tahoe.md)。
10. **OpenCore 菜单多出 `NO NAME` / `EFI` 无效项**：OpenCore 0.8.8+ 的 `EFI/Boot/` 需要隐藏文件 `.contentVisibility`（`Disabled`）和 `.contentFlavour`（`OpenCore`）；缺失时会把自身 `BOOTx64.EFI` 扫成通用条目。用 `shared/scripts/fix-opencore-picker-ghost.sh` 检查/补齐，详见 [`shared/docs/opencore-picker-ghost.md`](../../shared/docs/opencore-picker-ghost.md)。

## 从零恢复

1. 取一张 32G 以上 U 盘，格式化 FAT32，卷标 `1401`
2. 按目标系统选择 `macos-15-sequoia/config.plist` 或 `macos-26-tahoe/config.plist`，用 GenSMBIOS 生成自己的 MacPro7,1 序列号
3. 按对应版本的 `kexts/MANIFEST.md` 下载启用的 kext，按给定顺序放入 `EFI/OC/Kexts/`
4. 复制 `common/acpi/` 到 `EFI/OC/ACPI/`，在 config 的 `ACPI → Add` 里逐条启用
5. 把 `EFI/` 整个拷到 U 盘，`diskutil mount` 目标机 ESP 后替换 `EFI/OC`
6. 首次启动加 `-v` 看卡在哪，对照 `common/docs/OpenCore维护手册.md` 排错

完整细节见 [`common/docs/OpenCore维护手册.md`](common/docs/OpenCore维护手册.md)。