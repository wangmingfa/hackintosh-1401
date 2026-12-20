# kext 清单（macOS 26 Tahoe / 26.7.4）

适用于 **macOS 26 Tahoe**（本机验证版本 26.7.4 / 25G429）。共 18 条（16 个启用 + 2 个禁用），**加载顺序不可随意调换**。顺序与同目录 `config.plist → Kernel → Add` 的数组顺序一致。

> macOS 15 Sequoia 请改用 [`../macos-15-sequoia/kexts/MANIFEST.md`](../macos-15-sequoia/kexts/MANIFEST.md) 和对应 `config.plist`，两者不要混用。

| # | kext | 版本 | 启用 | 来源 |
|---|---|---|---|---|
| 1 | Lilu | 1.7.3 | ✅ | https://github.com/acidanthera/Lilu/releases |
| 2 | BlueToolFixup | 2.7.2 | ✅ | https://github.com/acidanthera/BrcmPatchRAM/releases |
| 3 | IntelBTPatcher | 2.5.4 | ✅ | https://github.com/lshbluesky/IntelBluetoothFirmware/releases （Tahoe 兼容分支，包名 `IntelBluetooth-2.5.4-RELEASE.zip`） |
| 4 | IntelBluetoothFirmware | 2.5.4 | ✅ | 同上（同一压缩包内） |
| 5 | AMFIPass | 1.4.1 | ✅ | https://github.com/dortania/AMFIPass/releases |
| 6 | AppleALC | 1.9.9 | ❌ 禁用 | https://github.com/acidanthera/AppleALC/releases （macOS 26 已移除 AppleHDA，改由 IOAudioHDA 驱动声卡；保留文件仅方便回滚） |
| 7 | RealtekRTL8111 | 2.4.2 | ✅ | https://github.com/Mieze/RTL8111_driver_for_OS_X/releases |
| 8 | RestrictEvents | 1.1.7 | ✅ | https://github.com/acidanthera/RestrictEvents/releases |
| 9 | VirtualSMC | 1.3.9 | ✅ | https://github.com/acidanthera/VirtualSMC/releases |
| 10 | SMCProcessor | 1.3.9 | ✅ | 同上（同一压缩包内） |
| 11 | SMCSuperIO | 1.3.9 | ✅ | 同上（同一压缩包内） |
| 12 | USBToolBox | 1.2.0 | ✅ | https://github.com/USBToolBox/kext/releases |
| 13 | UTBDefault | 1.0 | ✅ | 同上（`UTBDefault.kext`） |
| 14 | WhateverGreen | 1.7.2 | ✅ | https://github.com/acidanthera/WhateverGreen/releases |
| 15 | XHCI-unsupported | 0.9.2 | ✅ | 同上 USBToolBox kext 发布页 |
| 16 | itlwm | 2.3.0 | ❌ 禁用 | https://github.com/OpenIntelWireless/itlwm/releases |
| 17 | ForbiddenItlwm | 0.8.0-alpha.1 (Tahoe) | ✅ | https://github.com/retropineaple/ForbiddenItlwm/releases （包名 `ForbiddenItlwm-0.8.0-alpha.1-Tahoe.zip`） |
| 18 | IOAudioHDA | 1.0.8 | ✅ | https://github.com/chris1111/IOAudioHDA/releases （包名 `IOAudioHDA-1.0.8.zip`） |

> 注：
> - `itlwm` 与 `ForbiddenItlwm` 互斥，**只能启用一个**。本机禁用 `itlwm`，用 `ForbiddenItlwm` 解决 Wi‑Fi 开关灰掉的问题。`itlwm` 虽然禁用，但它的 `Info.plist` 里有明文 Wi‑Fi 配置，所以不入库。
> - `ForbiddenItlwm 0.8.0-alpha.1-Tahoe` 的 bundle ID 为 `com.retropineaple.ForbiddenItlwm`（旧版为 `org.forbiddenitlwm.ForbiddenItlwm`），OpenCore 的 `BundlePath` 仍是 `ForbiddenItlwm.kext`。macOS 26 不能使用旧的 0.7.0-beta.2 Sequoia 构建；安装脚本与说明见 `shared/docs/forbidden-itlwm-tahoe.md`。
> - **IOAudioHDA 不能与 AppleALC、VoodooHDA 等同时启用**。macOS 26 已移除 `AppleHDA.kext`，`AppleALC` 失去作用；`IOAudioHDA` 直接驱动 HDA 控制器和 codec，无需 `layout-id`，不修改系统卷。安装脚本与说明见 `shared/docs/ioaudiohda-tahoe.md`。
> - **Intel 蓝牙 kext 在 Tahoe 上必须用 lshbluesky 2.5.4 分支**。OpenIntelWireless 上游 2.4.0 不支持 macOS 26，会导致 `bluetoothd` 识别不到 AX210 并反复崩溃；`BlueToolFixup 2.7.2` 保留。`config.plist` 同时要在 `NVRAM → Delete` 中清理 `bluetoothExternalDongleFailed`、`bluetoothInternalControllerInfo`，避免残留 `01` 失败标记。安装脚本与说明见 `shared/docs/intel-bluetooth-tahoe.md`。

## 为什么按这个顺序

- `Lilu` 是所有插件的依赖，必须第一位
- `BlueToolFixup` → `IntelBTPatcher` → `IntelBluetoothFirmware` 是蓝牙补丁链，前置依赖不能断
- `VirtualSMC` 后面必须紧跟 `SMCProcessor` / `SMCSuperIO`，传感器才认
- `USBToolBox` 必须在 `UTBDefault` 之前，`XHCI-unsupported` 放最后
- `IOAudioHDA` 不依赖 Lilu/AppleALC，放最后即可；关键是它与 `AppleALC` 不能同时启用

## 校验方法

```bash
cd /Volumes/EFI/EFI/OC/Kexts
for k in *.kext; do
  printf "%-28s %s\n" "$k" "$(plutil -p "$k/Contents/Info.plist" | awk -F'"' '/CFBundleVersion/{print $4; exit}')"
done
```

把输出与本表对照，版本不一致或缺失就是升级/丢文件了。