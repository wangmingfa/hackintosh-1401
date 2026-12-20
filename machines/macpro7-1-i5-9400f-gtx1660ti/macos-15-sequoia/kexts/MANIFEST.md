# kext 清单（macOS 15 Sequoia / 15.8.3）

适用于 **macOS 15 Sequoia**（本机验证版本 15.8.3 / 24H241）。共 17 条（16 个启用 + 1 个禁用），**加载顺序不可随意调换**。顺序与同目录 `config.plist → Kernel → Add` 的数组顺序一致。

> macOS 26 Tahoe 请改用 [`../macos-26-tahoe/kexts/MANIFEST.md`](../macos-26-tahoe/kexts/MANIFEST.md) 和对应 `config.plist`，两者不要混用。

| # | kext | 版本 | 启用 | 来源 |
|---|---|---|---|---|
| 1 | Lilu | 1.7.3 | ✅ | https://github.com/acidanthera/Lilu/releases |
| 2 | BlueToolFixup | 2.7.2 | ✅ | https://github.com/acidanthera/BrcmPatchRAM/releases |
| 3 | IntelBTPatcher | 2.4.0 | ✅ | https://github.com/OpenIntelWireless/IntelBluetoothFirmware/releases |
| 4 | IntelBluetoothFirmware | 2.4.0 | ✅ | 同上（同一压缩包内） |
| 5 | AMFIPass | 1.4.1 | ✅ | https://github.com/dortania/AMFIPass/releases |
| 6 | AppleALC | 1.9.9 | ✅ | https://github.com/acidanthera/AppleALC/releases |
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
| 17 | ForbiddenItlwm | 0.7.0-beta.2 (Sequoia) | ✅ | https://github.com/retropineaple/ForbiddenItlwm/releases （包名 `ForbiddenItlwm-0.7.0-beta.2-Sequoia.zip`） |

> 注：`itlwm` 与 `ForbiddenItlwm` 互斥，**只能启用一个**。本机禁用 `itlwm`，用 `ForbiddenItlwm` 解决 Wi‑Fi 开关灰掉的问题。`itlwm` 虽然禁用，但它的 `Info.plist` 里有明文 Wi‑Fi 配置，所以不入库。
>
> macOS 15 仍有系统 `AppleHDA.kext`，主板声卡由 `AppleALC 1.9.9` + `DeviceProperties → layout-id=5` 驱动，**不需要** `IOAudioHDA.kext`。macOS 26 已移除 `AppleHDA`，不能沿用本清单的音频方案。

## 为什么按这个顺序

- `Lilu` 是所有插件的依赖，必须第一位
- `BlueToolFixup` → `IntelBTPatcher` → `IntelBluetoothFirmware` 是蓝牙补丁链，前置依赖不能断
- `VirtualSMC` 后面必须紧跟 `SMCProcessor` / `SMCSuperIO`，传感器才认
- `USBToolBox` 必须在 `UTBDefault` 之前，`XHCI-unsupported` 放最后

## 校验方法

```bash
cd /Volumes/EFI/EFI/OC/Kexts
for k in *.kext; do
  printf "%-28s %s\n" "$k" "$(plutil -p "$k/Contents/Info.plist" | awk -F'"' '/CFBundleVersion/{print $4; exit}')"
done
```

把输出与本表对照，版本不一致或缺失就是升级/丢文件了。