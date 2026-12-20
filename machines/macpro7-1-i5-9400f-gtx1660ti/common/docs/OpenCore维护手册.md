# 黑苹果 OpenCore 维护手册（本机专用）

- 适用机器：i5-9400F / 伪装 MacPro7,1；支持 macOS 15.8.3 Sequoia 与 macOS 26.7.4 Tahoe，配置已按系统版本分目录
- 最后更新：2026-12-20
- 本文件放在 U 盘（卷标 `1401`）根目录，随时可改可复制

> **选配置前先看系统版本**：macOS 15 用 `machines/macpro7-1-i5-9400f-gtx1660ti/macos-15-sequoia/config.plist`（AppleALC 启用），macOS 26 用 `.../macos-26-tahoe/config.plist`（AppleALC 禁用、IOAudioHDA 启用）。ACPI 与本文档放在 `.../common/` 共用。

---

## 0. 一句话现状

OpenCore 已经从 U 盘迁移到**硬盘 ESP（disk1s1，卷标 `EFI`）**，U 盘里那份完整保留，作为救援盘。当前系统为 macOS 26.7.4 Tahoe：无线驱动为 `ForbiddenItlwm 0.8.0-alpha.1-Tahoe`（原生 Wi‑Fi 界面），主板模拟音频由 `IOAudioHDA 1.0.8` 驱动（AppleHDA 在 Tahoe 已移除，AppleALC 已禁用）；蓝牙由 lshbluesky 维护的 `IntelBluetoothFirmware / IntelBTPatcher 2.5.4` 驱动板载 Intel AX210（细节见第 12 节）。

> ✅ **2026-12-20 重启验证通过**：系统升级到 macOS 26.7.4 (25G429) 后，将 EFI 内 `ForbiddenItlwm.kext` 替换为 `0.8.0-alpha.1-Tahoe`（bundle ID `com.retropineaple.ForbiddenItlwm`），Wi‑Fi 恢复并能正常连接网络。原 Sequoia 版 `0.7.0-beta.2` 在 macOS 26 上无法加载。详见 `shared/docs/forbidden-itlwm-tahoe.md`。

> ✅ **2026-12-20 音频修复验证通过**：Tahoe 移除 `AppleHDA.kext` 后 AppleALC+layout-id 失效；安装 `IOAudioHDA 1.0.8` 并停用 AppleALC 后重启，`Line Out (Green)` 恢复为默认输出，主板后置绿色插孔外接音箱有声。详见 `shared/docs/ioaudiohda-tahoe.md`。
>
> ✅ **2026-12-20 蓝牙修复验证通过**：拔掉外置 CSR dongle 后，上游 `IntelBluetoothFirmware / IntelBTPatcher 2.4.0` 在 Tahoe 上无法识别 AX210，蓝牙开关几秒后自动关且 `bluetoothd` 反复崩溃。替换为 lshbluesky 2.5.4 并补齐 NVRAM `Delete` 后重启，板载 AX210 蓝牙可正常开启并扫描设备。详见 `shared/docs/intel-bluetooth-tahoe.md`。

> ⚠️ 已知小毛病：`networksetup -getairportnetwork en0` 会报「未关联」，`system_profiler SPAirPortDataType` 里 Status 显示 `Network Service Inactive`，但接口实际是 `active`、有 IP、有默认路由，能正常上网，不用管它。

---

## 1. 硬件与系统

| 项目 | 情况 |
| --- | --- |
| CPU | Intel Core i5-9400F（9 代，无核显） |
| 内存 | 32 GB |
| 显卡 | NVIDIA GTX 1660 Ti 6 GB，NullMoth 驱动（NVRM / NVAccel / NVRMFB），Metal 3 可用，分辨率 1920x1080 |
| 机型伪装 | MacPro7,1 |
| 系统 | macOS 26.7.4，Build 25G429（Tahoe） |
| 有线网卡 | Realtek RTL8111（`en1`，MAC b4:2e:99:94:b3:86），驱动 RealtekRTL8111 2.4.2 |
| 无线网卡 | Intel AX210，PCI `8086:2725`；蓝牙部分 `8087:0032`（走 USB） |
| 引导 | OpenCore 1.0.9 DEBUG（DBG-109-2026-10-21） |
| boot-args | `-v debug=0x100 keepsyms=1 nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0 gfxrst=4 nvrmsettle=10000 nvfbhidpi=1` |

---

## 2. 磁盘结构

| 磁盘 | 内容 |
| --- | --- |
| disk0（1 TB，内置） | ESP 629 MB = `disk0s1`，卷标 `FEDORA`（Fedora 的引导分区）+ Fedora 相关分区（约 1 TB） |
| **disk1（120 GB，内置）** | **ESP 209.7 MB = `disk1s1`，卷标 `EFI`，OC 就装在这里**；MSR 16.8 MB（残留，无影响）；APFS 容器 119.8 GB = macOS 系统盘 |
| disk4（1 TB，内置） | `TOSHIBA DT01ACA100`；**数据盘**：GPT + `disk4s1` EFI（格式化为 GUID 后生成）+ `disk4s2` 卷标 `Data`（Journaled HFS+，931 GiB），挂载 `/Volumes/Data`；用户目录的下载/文档/影片/音乐已软链到这里，详见第 15 节 |
| U 盘（31.5 GB，MiniKing） | 卷标 `1401`：OC 备份 + macOS 安装/恢复环境 + 本手册 |

> 卷标说明：macOS 的 ESP 原来叫 `NO NAME`，已重命名为 `EFI`（挂载点 `/Volumes/EFI`）；Fedora 的 ESP 原来也叫 `NO NAME`，已重命名为 `FEDORA`。两个 ESP 现在名字不同，OC 界面里不会再出现两个同名的 `NO NAME`。

---

## 3. EFI 目录结构（硬盘 ESP）

```
/Volumes/EFI/EFI
├── Boot
│   ├── BOOTx64.EFI          ← OpenCore 引导桩（53 KB），不能删
│   ├── .contentVisibility   ← 隐藏文件，内容 Disabled，隐藏 OC 自身的通用引导项
│   └── .contentFlavour      ← 隐藏文件，内容 OpenCore
└── OC
    ├── config.plist                              ← 当前配置（Tahoe：ForbiddenItlwm + IOAudioHDA 启用）
    ├── config.plist.itlwm-working                ← 切回 itlwm 方案的完整配置（回滚用）
    ├── config.plist.before-1401-20261206-162054  ← 更早的历史版本
    ├── OpenCore.efi
    ├── ACPI / Drivers / Kexts / Resources / Tools
    └── Kexts
        ├── Lilu.kext              1.7.3（必须排第一）
        ├── BlueToolFixup.kext     2.7.2
        ├── IntelBTPatcher.kext    2.5.4（lshbluesky，Tahoe）
        ├── IntelBluetoothFirmware.kext 2.5.4（lshbluesky，Tahoe）
        ├── AMFIPass.kext          1.4.1（MinKernel 20.0.0）
        ├── AppleALC.kext          1.9.9          ← 已禁用（Tahoe 无 AppleHDA，保留文件便于回滚）
        ├── RealtekRTL8111.kext    2.4.2
        ├── RestrictEvents.kext    1.1.7
        ├── VirtualSMC.kext        1.3.9
        ├── SMCProcessor.kext      1.3.9
        ├── SMCSuperIO.kext        1.3.9
        ├── USBToolBox.kext        1.2.0
        ├── UTBDefault.kext        （USB 端口映射）
        ├── WhateverGreen.kext     1.7.2
        ├── XHCI-unsupported.kext
        ├── ForbiddenItlwm.kext    0.8.0-alpha.1-Tahoe  ← 当前启用（原生 Wi‑Fi，macOS 26）
        ├── itlwm.kext             2.3.0          ← 已禁用，留作回滚
        └── IOAudioHDA.kext        1.0.8          ← 当前启用（Tahoe 板载声卡驱动）
```

---

## 4. 启动链路

```
UEFI 固件
 └─ disk1s1\EFI\BOOT\BOOTx64.EFI   （OC 引导桩）
     └─ \EFI\OC\OpenCore.efi
         └─ config.plist → 注入各 kext → boot.efi → macOS
```

NVRAM 里的启动项已用 `bless` 指向 `disk1s1 \EFI\OC\OpenCore.efi`，可用下面命令确认：

```bash
nvram -p | grep -A2 efi-boot-device
```

如果 BIOS 不认这条记录，就进 BIOS 手动把「UEFI: 120GB SSD」设为第一启动项（见第 8 节）。

U 盘（`1401`）里还留着完全相同的一份 OC；**拔掉 U 盘应该照样能开机**，这就是迁移成功的标准。

---

## 5. 日常操作

### 5.1 挂载 / 卸载 EFI

```bash
diskutil list                        # 找到 macOS 盘的 ESP，本机是 disk1s1
sudo diskutil mount disk1s1          # 挂载后出现在 /Volumes/EFI
sudo diskutil unmount disk1s1        # 改完卸载
```

一定要认准 **disk1s1**，别挂错到 disk0s1（那是 Fedora 的 EFI）。

### 5.2 改任何东西之前先备份

```bash
cd /Volumes/EFI/EFI/OC
cp config.plist config.plist.bak-$(date +%Y%m%d-%H%M)
```

整份 EFI 备份：

```bash
cp -R /Volumes/EFI/EFI ~/Desktop/EFI-备份-$(date +%Y%m%d)
```

### 5.3 改 config.plist

**推荐用 ProperTree**（图形化 plist 编辑器，OpenCore 官方推荐）。不要用文本编辑器硬改 XML，容易把结构改坏。

命令行改法（改完必须校验）：

```bash
# 启用/禁用某个 kext 的示例
python3 - <<'EOF'
import plistlib
p = "/Volumes/EFI/EFI/OC/config.plist"
d = plistlib.load(open(p, 'rb'))
for e in d['Kernel']['Add']:
    if e['BundlePath'] == 'itlwm.kext':
        e['Enabled'] = False
    if e['BundlePath'] == 'ForbiddenItlwm.kext':
        e['Enabled'] = True
plistlib.dump(d, open(p, 'wb'), fmt=plistlib.FMT_XML, sort_keys=False)
print("ok")
EOF

plutil -lint /Volumes/EFI/EFI/OC/config.plist   # 必须输出 OK
```

### 5.4 新增 / 删除 kext

1. 把 `.kext` 放进 `EFI/OC/Kexts/`
2. 在 config.plist → `Kernel → Add` 里加一条，字段固定这几个：

| 键 | 值 |
| --- | --- |
| BundlePath | `xxx.kext` |
| Comment | 随便写，可为空 |
| Enabled | `true` |
| ExecutablePath | `Contents/MacOS/xxx`（无二进制的 kext 留空） |
| PlistPath | `Contents/Info.plist` |
| MaxKernel / MinKernel | 一般留空；有版本限制时填如 `20.0.0` |
| Arch | `Any` |

3. **顺序要求**：`Lilu.kext` 必须在最前面，依赖 Lilu 的 kext 排在它后面
4. 校验 `plutil -lint`，再重启

### 5.5 两套 Wi‑Fi 方案，怎么切

| 方案 | 效果 | 需要的东西 |
| --- | --- | --- |
| `ForbiddenItlwm`（当前启用） | 原生 Wi‑Fi：菜单栏图标、系统开关、扫描列表全部正常 | 只装 kext |
| `itlwm`（已禁用） | 能上网但**系统 Wi‑Fi 开关必然灰掉**（它把无线当有线网口，占用 en0），要靠 HeliPort 这个小软件连网 | itlwm.kext + HeliPort（U 盘 `WIFI/HeliPort.dmg`） |

**两者只能启用一个**，它们抢同一张 PCI 设备。切换方法：

- 切到 ForbiddenItlwm：把 config.plist 里 `ForbiddenItlwm.kext` 设 `true`、`itlwm.kext` 设 `false`
- 退回老方案：直接覆盖配置文件，重启

```bash
sudo cp /Volumes/EFI/EFI/OC/config.plist.itlwm-working /Volumes/EFI/EFI/OC/config.plist
```

新版原生 Wi‑Fi 第一次启动需要**手动连接一次热点并输密码**（热点名与密码见你本机的记录，公开文档不写明文），之后系统会记住。

### 5.6 清理 OC 日志

OC 是 DEBUG 版，会在 ESP 根目录（`/Volumes/EFI`）写 `opencore-*.txt`，时间长了占空间。定期删：

```bash
sudo rm -f /Volumes/EFI/opencore-*.txt
```

不想再写日志：config.plist → `Misc → Debug → Target` 改成 `0`（当前是 67）。

### 5.7 重置 NVRAM

开机时在 OC 选择界面按空格，选 `Reset NVRAM`，或进 BIOS 清 CMOS。

---

## 6. 把 OC 迁到另一块硬盘（换盘 / 重装时照做）

1. `diskutil list` 找到目标硬盘的 ESP（类型 EFI，通常 200~600 MB），记下标识如 `diskXs1`
2. `sudo diskutil mount diskXs1`
3. 先备份目标 ESP 原有内容到桌面
4. 复制 OC：
   ```bash
   sudo mkdir -p /Volumes/EFI/EFI/OC
   sudo cp -R /Volumes/1401/EFI/OC/. /Volumes/EFI/EFI/OC/
   ```
5. 放引导桩（先把原有 `BOOTx64.EFI` 备份改名）：
   ```bash
   sudo cp /Volumes/EFI/EFI/Boot/BOOTx64.EFI /Volumes/EFI/EFI/Boot/BOOTx64.EFI.旧
   sudo cp /Volumes/1401/EFI/BOOT/BOOTX64.EFI /Volumes/EFI/EFI/Boot/BOOTx64.EFI
   ```
6. 写启动项：
   ```bash
   sudo bless --mount /Volumes/EFI --setBoot --file /Volumes/EFI/EFI/OC/OpenCore.efi --shortform
   ```
7. **拔掉 U 盘重启**，能进系统就算迁移成功；进不去就进 BIOS 把这块盘设为第一启动项
8. 验证成功之前，**不要把 U 盘里的 EFI 删掉**

---

## 7. 故障恢复

### 7.1 怎么判断问题在哪

| 现象 | 大概率原因 | 处理 |
| --- | --- | --- |
| 开机黑屏 / 卡苹果 / 卡代码 | kext 或 config 改动有误 | 拔 U 盘用 U 盘 OC 启动；回来改硬盘 ESP |
| 进了系统但没有 Wi‑Fi 图标、开关灰 | ForbiddenItlwm 没加载成功 | 看 `kextstat \| grep -i forbidden`；没有就回滚 config |
| Wi‑Fi 有但连不上、没有网 | 没连热点 / 代理设置丢失 | 重新连热点；检查系统代理 |
| 完全开不了机，BIOS 里没启动项 | ESP 里的 OC 损坏 | 用 U 盘启动后覆盖 EFI，或用 Fedora / PE 访问 ESP |
| macOS 更新后失效 | OC/kext 版本不匹配 | 用 U 盘安装器回滚，再升级 OC；macOS 26 需使用 `ForbiddenItlwm-0.8.0-alpha.1-Tahoe`（见 `shared/docs/forbidden-itlwm-tahoe.md`） |

### 7.2 最常用的一招：从 U 盘回灌

U 盘里那份 EFI 是随时可用的完整备份：

```bash
# 从 U 盘启动进系统后执行
sudo diskutil mount disk1s1
sudo cp -R /Volumes/1401/EFI/OC/. /Volumes/EFI/EFI/OC/
sudo reboot
```

### 7.3 连 U 盘 OC 都进不去

用 Fedora（disk0）或任意 Windows PE 挂载 `disk1s1`，把桌面备份 `EFI-备份-日期` 覆盖回 `\EFI`，或只替换 `\EFI\OC\config.plist`。

### 7.4 只回滚配置（不动 kext）

```bash
sudo cp /Volumes/EFI/EFI/OC/config.plist.itlwm-working /Volumes/EFI/EFI/OC/config.plist
```

---

## 8. BIOS 设置（重装或大版本升级后要复查）

| 项 | 设置 |
| --- | --- |
| Secure Boot | Disabled |
| CSM | Disabled（纯 UEFI） |
| Above 4G Decoding | Enabled |
| VT-d | Disabled（或加 `dart=0`） |
| Serial Port | Disabled |
| CFG Lock | Disabled（有则关） |
| XHCI Hand-off | Enabled |
| 启动顺序 | 第一项设为「UEFI: 120GB SSD」或 OpenCore |

Windows 的引导文件已删除，BIOS 里残留的「Windows Boot Manager」项已经失效，可以直接删掉。

---

## 9. 备份清单

| 位置 | 内容 |
| --- | --- |
| `~/Desktop/黑苹果EFI备份-20261206/` | 迁移前 U 盘的整份 EFI（25 MB） |
| `~/Desktop/硬盘EFI备份-20261206/` | 硬盘 ESP 原有内容（含已删除的 Windows EFI，35 MB） |
| `/Volumes/EFI/EFI/OC/config.plist.itlwm-working` | 切回 itlwm 的完整配置 |
| `~/Desktop/OC-蓝牙前-20261206-2232/` | 装蓝牙 kext 之前的整份 OC（41 MB） |
| `~/Desktop/OC-蓝牙NVRAM前-2248/config.plist` | 加蓝牙 NVRAM 变量之前的 config |
| `/Volumes/EFI/EFI/OC/config.plist.bak-蓝牙NVRAM-*` | ESP 内的同版本备份 |
| `/Volumes/1401/EFI/` | 救援用 OC（与硬盘那份同源） |

升级系统前，建议再复制一份当下可用的 EFI 到 U 盘：

```bash
cp -R /Volumes/EFI/EFI /Volumes/1401/EFI-备份-$(date +%Y%m%d)
```

---

## 10. 注意事项 / 已知问题

1. **安卓手机 USB 共享网络 macOS 原生不支持**（RNDIS 协议），插上也不会多出网卡。要上网用手机热点走 Wi‑Fi，或者接有线。
2. **系统代理**（127.0.0.1:7890，Clash）是绑在具体网络服务上的。Wi‑Fi 服务重建后，要在「系统设置 → 网络 → Wi‑Fi → 详细信息 → 代理」里重新填一次。
3. disk1 里还留着一个 16.8 MB 的 MSR 分区，是 Windows 残留，不影响使用，别动它。
4. ESP 只有 209.7 MB，现在用了约 42 MB，**不要往里放镜像、音乐这些东西**。
5. OC 是 DEBUG 版，会写日志（见 5.6）。
6. 蓝牙已经装好并跑通，细节见第 12 节。**别把 NVRAM 里那两个蓝牙变量删掉，也别把 Tahoe 的 Intel 蓝牙 kext 降回 2.4.0**，否则 `bluetoothd` 会回到每 17 秒崩一次的循环。
7. 升级 macOS 前：备份 EFI → 更新 OC 到对应版本 → 更新 Lilu/WhateverGreen/VirtualSMC 等 → 再升级。升级失败用 U 盘的恢复环境（OC 界面里选 Recovery）回滚。
8. 改完 config **一定**跑 `plutil -lint`，语法坏了就开不了机。

---

## 11. 命令速查

```bash
# 看当前无线驱动
kextstat | grep -iE "itlwm|forbidden"

# 看网络端口（有没有 Wi-Fi 硬件端口）
networksetup -listallhardwareports

# 看默认路由走哪个网口
route -n get default | grep interface

# 挂载/卸载 EFI
sudo diskutil mount disk1s1
sudo diskutil unmount disk1s1

# 校验 config
plutil -lint /Volumes/EFI/EFI/OC/config.plist

# 查看 kext 版本
/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" \
  /Volumes/EFI/EFI/OC/Kexts/ForbiddenItlwm.kext/Contents/Info.plist

# 看 OC 启动日志
ls /Volumes/EFI/opencore-*.txt | tail -1 | xargs tail -50
```

---

## 12. 蓝牙（板载 Intel AX210，macOS 26 Tahoe）

### 12.1 现状

2026-12-20 实测：升级到 macOS 26.7.4 后，拔掉外置 CSR8510 dongle，使用板载 Intel AX210 蓝牙（USB `8087:0032`）。更新 kext 与 NVRAM 配置后重启，系统设置里蓝牙开关保持开启，可正常扫描到附近设备，`bluetoothd` 不再崩溃。

> 历史记录：2026-12-06（macOS 15 Sequoia 时期）曾用 `BlueToolFixup 2.7.2` + `IntelBTPatcher / IntelBluetoothFirmware 2.4.0`，当时实际接活的是外置 CSR8510 dongle（`0a12:0001`，BD_ADDR `00:1a:7d:da:71:0a`）。这套 2.4.0 驱动在 macOS 26 上不兼容，已不能用于 Tahoe 配置。

### 12.2 必须的组件（Tahoe）

| 位置 | 内容 | 作用 |
| --- | --- | --- |
| `Kexts/IntelBluetoothFirmware.kext`（2.5.4） | 给板载 Intel 蓝牙刷固件 | 用 [lshbluesky 分支](https://github.com/lshbluesky/IntelBluetoothFirmware/releases/tag/v2.5.4)，包含 Tahoe 兼容与 AX210 新固件 |
| `Kexts/IntelBTPatcher.kext`（2.5.4） | 打补丁适配 Tahoe 的 USB/HCI 行为 | 同上（同一压缩包内） |
| `Kexts/BlueToolFixup.kext`（2.7.2） | 绕过 Monterey 以后「必须 Broadcom 芯片」的校验 | 保留，继续生效 |
| config `NVRAM → Add` | `bluetoothExternalDongleFailed = 00`（1 字节）、`bluetoothInternalControllerInfo = 14 个 0 字节` | 少了这两个，`bluetoothd` 会陷入每 17 秒崩溃重启的死循环 |
| config `NVRAM → Delete` | 同上两个键名 | 每次启动先清掉上次残留的 `bluetoothExternalDongleFailed = 01` 失败标记 |

`Kernel → Add` 里的顺序（前五条不要乱动）：Lilu → BlueToolFixup → IntelBTPatcher → IntelBluetoothFirmware → 其余。

> 为什么必须用 2.5.4：OpenIntelWireless 上游 2.4.0 声明支持的最高内核只到 Sequoia（macOS 15）。Tahoe 上虽然 `kmutil showloaded` 能看到 kext 已加载，但兼容补丁不生效，日志会出现 `[bm3_usb] Can't obtain vendorID and productID`、`External Bluetooth dongle was not found -- setting chipset to default BCM_4350C2`、`Transport layer initialization failed`，系统只显示占位的 `BCM_4350C2 / Address NULL / State Off`，蓝牙打开几秒后自动关闭。

### 12.3 NVRAM 变量怎么配

用 ProperTree 打开 `/Volumes/EFI/EFI/OC/config.plist`，GUID 为 `7C436110-AB2A-4BBB-A880-FE41995C9F82`：

`NVRAM → Add`：

| 键名 | 类型 | 值 |
| --- | --- | --- |
| `bluetoothExternalDongleFailed` | Data | `00` |
| `bluetoothInternalControllerInfo` | Data | `0000000000000000000000000000`（14 个 0 字节） |

`NVRAM → Delete` 数组中加入：

- `bluetoothExternalDongleFailed`
- `bluetoothInternalControllerInfo`

存盘后一定要 `plutil -lint /Volumes/EFI/EFI/OC/config.plist`，通过再重启。

### 12.4 一键安装与回滚

脚本：`shared/scripts/install-intel-bluetooth-tahoe.sh`，会备份 EFI、替换两个 kext、补齐 NVRAM 配置。说明与手动步骤见 `shared/docs/intel-bluetooth-tahoe.md`。

### 12.5 出问题怎么查（按顺序看）

```bash
# 1. 服务是不是还在崩（重点看 ELAPSED 是否连续增长、崩溃报告时间是否停在开机前）
ps -o pid,lstart,etime -p $(pgrep bluetoothd | head -1)
ls -t /Library/Logs/DiagnosticReports/ExcUserFault_bluetoothd-*.ips 2>/dev/null | head -2

# 2. 控制器有没有被接住（要看到 TransportConnected = Yes 和 BTAddress）
ioreg -r -c IOBluetoothHCIController -w0 -l | grep -E "Transport|BTAddress"

# 3. 蓝牙 kext 是否加载且版本为 2.5.4
kmutil showloaded | grep -iE "IntelBluetoothFirmware|IntelBTPatcher|BlueToolFixup"

# 4. NVRAM 失败标记是否为 00
nvram -p | grep -i bluetooth

# 5. 是不是真的在扫描（有 Device found 就说明射频在工作）
log show --last 5m --predicate 'process == "bluetoothd"' | grep "Device found" | tail -3
```

判断口径：

- 崩溃报告时间**停在开机之前**、`etime` 一直涨 → 服务稳定，问题不在驱动层
- 出现 `EXC_GUARD / LIBSYSTEM / Application Triggered Fault`（`namespc 18 reason_code 0x2`）或 `Transport layer initialization failed` → 优先检查 12.2 的 kext 版本和 NVRAM 配置
- `system_profiler SPBluetoothDataType` 显示 `BCM_4350C2 / Address NULL` → 控制器没被正确接管，检查 `IntelBluetoothFirmware` 是否为 2.5.4、`bluetoothExternalDongleFailed` 是否为 `00`
- 屏幕/`system_profiler` 显示有延迟时，以日志里的 `Device found` 和系统设置里能否扫描为准

### 12.6 组件下载地址

```bash
# IntelBluetoothFirmware / IntelBTPatcher 2.5.4（lshbluesky，Tahoe 兼容）
curl -L -o IntelBluetooth-2.5.4-RELEASE.zip \
  https://github.com/lshbluesky/IntelBluetoothFirmware/releases/download/v2.5.4/IntelBluetooth-2.5.4-RELEASE.zip

# BlueToolFixup 2.7.2（acidanthera/BrcmPatchRAM）
curl -L -o BrcmPatchRAM-2.7.2-RELEASE.zip \
  https://github.com/acidanthera/BrcmPatchRAM/releases/download/2.7.2/BrcmPatchRAM-2.7.2-RELEASE.zip
```

---

## 13. 本机变更记录

| 日期 | 变更 |
| --- | --- |
| 2026-12-06 | 无线驱动从 `itlwm 2.3.0` 换成 `ForbiddenItlwm 0.7.0-beta.2`，恢复原生 Wi‑Fi 界面；原配置存为 `config.plist.itlwm-working` |
| 2026-12-06 | OpenCore 从 U 盘（1401）迁移到硬盘 ESP（`disk1s1`，卷标改为 `EFI`），NVRAM 启动项指向 `\EFI\OC\OpenCore.efi` |
| 2026-12-06 | 删除硬盘 ESP 里的 Windows EFI（`EFI/Microsoft`，32 MB），备份在桌面 |
| 2026-12-06 | 网络服务 `Ethernet`（绑 Wi‑Fi/en0）改名为 `Wi‑Fi`，代理设置随之保留 |
| 2026-12-06 22:10 | 重启验证通过：拔掉 U 盘从硬盘引导成功，Wi‑Fi 正常联网（192.168.3.52） |
| 2026-12-06 22:32 | 装入 `BlueToolFixup 2.7.2` + `IntelBTPatcher 2.4.0` + `IntelBluetoothFirmware 2.4.0`，改前整份 OC 备份到桌面 |
| 2026-12-06 22:48 | NVRAM 增加 `bluetoothExternalDongleFailed`、`bluetoothInternalControllerInfo`，止住 `bluetoothd` 的崩溃循环 |
| 2026-12-06 23:20 | 冷启动验证：蓝牙可用（控制器为外置 CSR dongle，BD_ADDR `00:1a:7d:da:71:0a`），`bluetoothd` 稳定不崩 |
| 2026-12-06 23:45 | Fedora 的 ESP（disk0s1）卷标由 `NO NAME` 改为 `FEDORA`；U 盘（disk3s1）的 FAT 卷标由 `NO NAME` 改为 `1401`，消除 Picker 里两个同名 `NO NAME` |
| 2026-12-20 | 系统升级到 macOS 26.7.4 (25G429) Tahoe；Wi‑Fi 失效，已通过脚本备份 EFI 并替换 `ForbiddenItlwm.kext` 为 `0.8.0-alpha.1-Tahoe`，重启后 Wi‑Fi 恢复；修复记录见 `shared/docs/forbidden-itlwm-tahoe.md` |
| 2026-12-20 | Tahoe 移除 `AppleHDA.kext` 导致板载音频消失；安装 `IOAudioHDA 1.0.8`、停用 `AppleALC 1.9.9`，重启后主板后置插孔有声；修复记录见 `shared/docs/ioaudiohda-tahoe.md` |
| 2026-12-20 | 仓库配置按 macOS 版本拆分：`macos-15-sequoia/`、`macos-26-tahoe/` 各放 config + kext 清单，`common/` 放共享 ACPI 与文档 |
| 2026-12-20 | Tahoe 下板载 AX210 蓝牙失效（开关几秒自动关闭、`bluetoothd` 循环崩溃）；将 `IntelBluetoothFirmware / IntelBTPatcher` 从 2.4.0 升级到 lshbluesky 2.5.4，并在 `NVRAM → Delete` 增加两个蓝牙变量，重启后板载蓝牙恢复正常；修复记录见 `shared/docs/intel-bluetooth-tahoe.md` |

### 网络服务名被清掉时怎么重建

```bash
networksetup -listallnetworkservices                  # 看当前有哪些服务
networksetup -renamenetworkservice "旧名字" "Wi-Fi"    # 改名
networksetup -listnetworkserviceorder                 # 确认 Wi-Fi 绑在 en0
networksetup -getwebproxy "Wi-Fi"                     # 确认代理还在（127.0.0.1:7890）
```

如果改名后「系统设置 → 网络」里顺序乱了，把 Wi‑Fi 拖到第一位即可。

---

## 14. 引导界面（Picker）条目与默认启动项

### 14.1 每个条目是怎么来的

OC 会给**每个能找到 `\EFI\BOOT\BOOTx64.EFI` 的卷**生成一条自动条目，标题直接用 **FAT 引导扇区里的卷标**（偏移 0x47 那 11 个字节），不是 Finder 里显示的文件夹名。所以同一个卷，Finder 显示 `1401` 而 OC 显示 `NO NAME` 完全可能——两处读的不是同一个字段。

| Picker 里看到的 | 实际是什么 |
| --- | --- |
| `MacOS` | macOS 系统盘（APFS） |
| `Recovery 15.8.3 (dmg)` | macOS 恢复分区 |
| `1401` | U 盘 EFI 里的引导桩（`EFI/BOOT/BOOTx64.efi`） |
| `1401 (dmg)` | U 盘里的 macOS 恢复环境（`com.apple.recovery.boot`） |
| `FEDORA` | Fedora 的 ESP（`disk0s1`，629 MB） |

以前出现两个 `NO NAME`，是因为 Fedora 的 ESP 和 U 盘的 FAT 卷标都写着 `NO NAME`，而 Finder 里显示 `1401` 是因为目录项里存的是 1401。

### 14.2 卷标怎么改（改了 OC 才会显示新名字）

```bash
sudo diskutil mount disk0s1          # 先挂载
diskutil rename disk0s1 FEDORA       # 改的是 FAT 引导扇区卷标
diskutil rename disk3s1 "1401"       # U 盘同理
```

验证要直接读引导扇区，不能只看 Finder：

```bash
sudo dd if=/dev/rdisk0s1 of=/tmp/s0.bin bs=512 count=1
python3 -c "d=open('/tmp/s0.bin','rb').read(); print(repr(d[0x47:0x52]))"
```

### 14.3 默认启动项

OC 的逻辑：先拿 NVRAM 里的 `efi-boot-device` 去匹配已有条目，**匹配不上就选列表里的第一条**（按字母排序）。本机 `efi-boot-device` 指向 `disk1s1\EFI\OC\OpenCore.efi`（OC 自己），匹配不到任何条目，于是默认落在字母最前的 `1401`。

正确做法是用 OC 自带的「设为默认」，不用改 config：

1. 进 Picker，光标移到 **MacOS**
2. 按住 **Ctrl** 再按 **Enter**（或 Ctrl + 数字键）
3. 之后每次开机默认选中 MacOS，结果存在 NVRAM 里

前提 `Misc → Security → AllowSetDefault = true`，本机已经是 `true`，可以直接用。

> `Misc → Boot → Timeout = 5`：5 秒不动自动进默认项。默认项没设成 macOS 之前，插着 U 盘会自动进 U 盘恢复环境，拔掉 U 盘会自动进 FEDORA，所以先把默认定下来。

### 14.4 让列表更干净

- **拔掉 U 盘**：`1401` 和 `1401 (dmg)` 两条立刻消失
- `Misc → Boot → HideAuxiliary = true`：隐藏 Recovery / Tools / Reset NVRAM 等辅助条目，进 Picker 按**空格**才显示
- 不用的 Linux / Windows 分区删掉，对应条目也会消失

### 14.5 多出 `NO NAME` / `EFI` 无效项：缺 `.contentVisibility`

**2026-12-20 本机遇到并已修复**：OpenCore 菜单在 Windows 和 MacOS 之间多出一个 `NO NAME` 通用硬盘图标。根因不是 Windows ESP 的 `bootx64.efi`，而是 OpenCore 所在 ESP（`disk1s1`）的 `EFI/Boot/` 里缺少 OpenCore 0.8.8+ 发行版自带的隐藏文件：

- `EFI/Boot/.contentVisibility`：内容 `Disabled`，隐藏 OpenCore 自己的 `BOOTx64.EFI` 生成的通用引导项；
- `EFI/Boot/.contentFlavour`：内容 `OpenCore`。

当时 `EFI/OC/` 里已有这两个隐藏文件，但 `EFI/Boot/` 里没有，导致 `BOOTx64.EFI` 被当成外部通用条目显示为 `NO NAME`。补上 `EFI/Boot/.contentVisibility`（`Disabled`）后重启，`NO NAME` 消失，Windows 条目正常。

检查和修复：

```bash
cd /path/to/hackintosh-1401    # 换成你本机的仓库路径
sudo ./shared/scripts/fix-opencore-picker-ghost.sh --check   # 只检查
sudo ./shared/scripts/fix-opencore-picker-ghost.sh           # 自动备份并补齐
```

手动检查：

```bash
sudo diskutil mount disk1s1
ls -la /Volumes/EFI/EFI/Boot
xxd /Volumes/EFI/EFI/Boot/.contentVisibility   # 期望 8 字节 Disabled
```

手动修复：

```bash
printf 'Disabled' | sudo tee /Volumes/EFI/EFI/Boot/.contentVisibility >/dev/null
printf 'OpenCore' | sudo tee /Volumes/EFI/EFI/Boot/.contentFlavour >/dev/null
sync
sudo diskutil unmount disk1s1
```

注意：`EFI/Boot/BOOTx64.EFI` 是 OpenCore 引导桩，**不要删**；`.contentVisibility = Disabled` 只隐藏 Picker 条目，不影响 BIOS 正常从它启动 OpenCore。完整说明见 `shared/docs/opencore-picker-ghost.md`。

## 15. 存储方案：1TB 机械盘做数据盘（2026-12-07）

### 15.1 为什么这么做

系统盘是 120G SSD（`WDC WDS120G2G0A`，disk1），装完 macOS 只用了约 40G，但长期用必然被下载、图片、视频吃掉。机器上还有一块 1TB 机械盘（原 NTFS，卷名「软件」），把它格式化成 HFS+ 当作数据盘，把用户目录里的大目录软链过去，是这台机器性价比最高的扩容方式——**系统盘不扩容也能永久不紧张**。

结论：`/Volumes/Data` 承接 `下载 / 文档 / 影片 / 音乐 / 图片` 的落盘，系统盘只留系统、应用和活跃数据。

### 15.2 关键标识（别认错盘）

| 项目 | 值 |
|---|---|
| 目标物理盘 | **disk4**，`TOSHIBA DT01ACA100`，1TB，SATA 内置，机械盘，SMART 已验证 |
| 数据卷 | `/Volumes/Data`，`disk4s2`，Journaled HFS+，931Gi 可用 |
| Volume UUID | `90913DFA-C852-37DF-92DC-D078224FF231` |
| 容易认错的盘 | `TOSHIBA HDDWD110`（disk0，Fedora 在用）；`WDC WDS120G2G0A`（disk1，系统 SSD） |

> 磁盘工具左侧显示的是产品型号（`TOSHIBA HDDWD110 Media`），`diskutil info` 显示固件型号（`DT01ACA100`），**同一块盘的两个名字**，别被吓到。系统里有两块 1TB 东芝机械盘，选错就毁 Fedora 或系统。

### 15.3 格式化（必须选对的三个选项）

磁盘工具 → 菜单「显示」→ **显示所有设备** → 选中 `TOSHIBA DT01ACA100 Media` → 抹掉：

- 名称：`Data`
- 格式：**Mac OS 扩展（日志式）**（不要选「区分大小写」，Adobe/Steam/照片图库都会出兼容问题）
- 方案：**GUID 分区图**

也可以直接抹卷（选中 `软件` 那个卷，只重写文件系统，不重建分区表），效果一样、更稳。

**踩过的两个坑：**

1. **`-69888` 卸载失败 / 「进程 116 (mds) 正在使用」**：Spotlight 索引守护进程占着这块 NTFS 盘。此时 `mdutil -i off` 会报 `-400 unknown indexing state`（因为已格式化的 NTFS 是 FSKit 挂载，不受 Spotlight 索引管理），`diskutil unmount force` 也无效。可行的解法：把该盘加进「系统设置 → Siri 与聚焦 → 聚焦隐私」后重试；仍不行就重启进 **Recovery**，在 Recovery 的磁盘工具里抹（那里没有 mds，必定成功）。
2. 选盘别选成 `HDDWD110`。

### 15.4 数据盘目录结构

```
/Volumes/Data
├─ Downloads      下载（浏览器、迅雷默认落点）
├─ Documents      文档
├─ Pictures       图片（含后续要迁入的照片图库）
├─ Movies         影片
├─ Music          音乐
├─ Projects       （真有项目再往里放）
└─ Installers     旧 dmg / 安装包归档
```

创建 + 权限：

```bash
mkdir -p /Volumes/Data/{Downloads,Documents,Pictures,Movies,Music,Projects,Installers}
sudo chown -R "$USER:staff" /Volumes/Data
sudo diskutil enableOwnership /Volumes/Data   # 非启动的 HFS+ 卷有时会忽略所有权
```

### 15.5 迁移标准目录：为什么必须 `sudo` + 终端

macOS 对「下载 / 文档 / 图片 / 影片 / 音乐」这几个标准目录有**系统级保护**：

- 目录**里面的内容**读写没问题
- 目录**本身**不允许第三方 App 改名或移动——Finder 右键没有「重新命名」，连已经授予「完全磁盘访问权限」的 App 也会被 `EPERM` 拒绝（本机实测：`com.work.pc.doubao` 在 TCC 里已经是 `allowed`，`mv` 依旧 Permission denied）
- **只有用户自己发起的、带 root 的终端进程能改**

所以流程固定为：复制 → 校验 → sudo 改名 → sudo 建软链。

```bash
# 1) 复制并校验（以 Downloads 为例）
ditto ~/Downloads /Volumes/Data/Downloads
find /Volumes/Data/Downloads -type f | wc -l    # 与源目录文件数一致
du -sh /Volumes/Data/Downloads                   # 与源目录大小一致

# 2) 改名 + 建软链（必须在终端里带 sudo，App 内执行无效）
sudo mv ~/Downloads ~/Downloads.old
sudo ln -s /Volumes/Data/Downloads ~/Downloads

# 3) 其余三个同理
sudo mv ~/Documents ~/Documents.old; sudo ln -s /Volumes/Data/Documents ~/Documents
sudo mv ~/Movies    ~/Movies.old;    sudo ln -s /Volumes/Data/Movies    ~/Movies
sudo mv ~/Music     ~/Music.old;     sudo ln -s /Volumes/Data/Music     ~/Music
```

**2026-12-07 实际已完成**：`下载 / 文档 / 影片 / 音乐 / 图片` 五个目录已全部换成软链，均通过读写测试；`~/Downloads.old` 等副本连同内容已全部清理（空壳目录同样受保护，需在终端 `sudo rm -rf` 才能删掉）。

### 15.6 验证命令（改完必跑）

```bash
ls -ld ~/Downloads ~/Documents ~/Movies ~/Music ~/Pictures   # 应显示 lrwxr-xr-x ... -> /Volumes/Data/xxx
readlink ~/Downloads                             # /Volumes/Data/Downloads
echo hi > ~/Downloads/_t && cat /Volumes/Data/Downloads/_t && rm ~/Downloads/_t
mdutil -s /Volumes/Data                          # 应为 "Indexing enabled"
df -h / /Volumes/Data
```

### 15.7 照片图库迁移（已完成 2026-12-07）

**实际做法（推荐，比手动选库更省事）：**

1. 完全退出「照片」（⌘Q），确认 `pgrep -x Photos` 无输出
2. 用 `ditto` 把图库和 `~/Pictures` 里的图片**复制**到 `/Volumes/Data/Pictures/`（复制，不是移动，原库留作保险）
3. `sudo mv ~/Pictures ~/Pictures.old` + `sudo ln -s /Volumes/Data/Pictures ~/Pictures`
4. 打开「照片」验证：本机图库数据库 `Photos.sqlite` 里 85 个资源全部可见、可编辑、可导入

> 关键点：整目录换成软链后，`~/Pictures/Photos Library.photoslibrary` 这个路径仍然有效，只是实际解析到数据盘——**照片 App 不需要重新"选择图库"**，也不会产生两份图库。这比「Option 键手动选库」少一步、更不容易出错。

**备选方案（官方路径，只迁图库不迁目录时用）：**

1. 退出「照片」→ 复制图库到 `/Volumes/Data/Pictures/`
2. 按住 **Option** 打开「照片」→「选择图库」里选新位置的图库
3. 确认照片全、能编辑，再处理旧的

**收尾**：全部验证通过后再 `sudo rm -rf ~/Pictures.old`（`~/Pictures.old` 含 33M 图库，是最后一份原始副本）。

> 图库若开了 iCloud 照片（本机有 `IPXDefaultDidPromoteiCloudPhotos` 标记），迁移后先确认同步正常（拍一张照看是否上传/出现在照片 App），再删旧库。

### 15.8 回退方法

任一目录要退回系统盘：

```bash
sudo rm ~/Downloads                                  # 删软链（不是删数据）
sudo mkdir ~/Downloads
sudo ditto /Volumes/Data/Downloads ~/Downloads       # 把数据搬回来
```

如果要整块盘放弃数据盘角色：把上面四个软链按同样方式退回，再 `diskutil eraseDisk` 重新格式化即可。

### 15.9 日常注意

- 数据盘是**机械盘**，适合存媒体和大文件；别放 Docker/虚拟机镜像、Xcode DerivedData、pnpm store 这类海量小文件，会明显变慢
- 盘没挂载时（极少见，内置 SATA 开机即挂），软链会指向不存在的路径，写文件会报错而不是悄悄写到系统盘
- 软链不等于备份：数据只有一份，重要文件仍需另外存一份
- HFS+ 大小写不敏感，将来跑对大小写敏感的代码（`README` / `readme` 并存）会冲突，届时改用 APFS 卷即可

### 15.10 变更记录（追加）

- 2026-12-07 11:09 将 disk4（TOSHIBA DT01ACA100）由 NTFS 格式化为 HFS+ 卷 `Data`，931Gi
- 2026-12-07 11:24 `~/Downloads` → `/Volumes/Data/Downloads`（14 个文件 / 2.5G 校验一致）
- 2026-12-07 11:39 `~/Documents`、`~/Movies`、`~/Music` 同样换软链
- 2026-12-07 12:06 删除旧副本内容
- 2026-12-07 12:20 `sudo rm -rf` 清掉 `Downloads.old` / `Documents.old` / `Music.old` 空壳，家目录恢复干净
- 2026-12-07 12:13 `~/Pictures` → `/Volumes/Data/Pictures`，图库（85 个资源 / 32M）与截图一并迁入，照片 App 验证正常
- 2026-12-07 12:40 `sudo rm -rf ~/Pictures.old` 已执行，五个目录的旧副本全部清空


## 16. GitHub 仓库维护（2026-12-07 起）

公开仓库：<https://github.com/wangmingfa/hackintosh-1401>

### 16.1 为什么用仓库而不是只留 U 盘

U 盘是"能救命的备份"，仓库是"能讲清楚为什么这么配的档案"。两者互补：

- U 盘：断电、换盘、系统起不来时，插上就能开机（含完整 EFI 二进制）
- 仓库：记录版本、变更原因、踩过的坑，给别人抄，也给自己半年后回看

### 16.2 存放位置与结构约定

仓库放在数据盘的 `Projects` 目录下（即 `<数据盘>/Projects/hackintosh-1401`），**直接用真实路径访问**，家目录里不再留软链。483KB 的纯文本本来放系统盘也无所谓，但放在 Projects 下可以和代码仓库统一管理，将来体积涨起来（比如加截图）也不占系统盘。

家目录有一个 `~/AGENTS.md`，写明「项目一律放 `<数据盘>/Projects`」，以及数据盘各目录的用途。新装机器或换人接手时先看它。


```
machines/<SMBIOS机型>-<CPU>-<显卡>/     一台机器一个目录
  machine.yaml                          结构化元数据（含 supported_macos）
  README.md                             硬件表、各系统版本选择、已知问题、恢复步骤
  common/                               不区分系统版本的共享文件
    acpi/                               SSDT
    docs/OpenCore维护手册.md             本文件
  macos-15-sequoia/                     macOS 15 专用配置
    config.plist                        已脱敏的 OC 配置
    kexts/MANIFEST.md                   kext 版本 + 下载地址（不放二进制）
  macos-26-tahoe/                       macOS 26 专用配置
    config.plist                        已脱敏的 OC 配置
    kexts/MANIFEST.md                   kext 版本 + 下载地址（不放二进制）
shared/scripts/                         脱敏、自检、快照导出、软链校验、Tahoe 修复脚本
```

目录名规则：`macpro7-1-i5-9400f-gtx1660ti` 这种「SMBIOS 机型 + CPU + 显卡」。换硬件时**新建目录**，不要覆盖；同一台机器只是调参就在对应系统版本目录改，靠 commit + tag 留版本；跨系统版本公共的文件放 `common/`。

### 16.3 常用脚本怎么用

```bash
cd /path/to/hackintosh-1401    # 换成你本机的仓库路径

# 1) 从 ESP 导出某个 macOS 版本的可公开快照：脱敏 config + 同步公共 ACPI + 打印 kext 版本
sudo diskutil mount disk1s1          # ESP 挂载要管理员权限
./shared/scripts/export-machine-snapshot.sh \
  machines/macpro7-1-i5-9400f-gtx1660ti/macos-26-tahoe /Volumes/EFI/EFI/OC

# 2) 单独脱敏某一个 config
./shared/scripts/scrub-config.sh /Volumes/EFI/EFI/OC/config.plist 输出.plist

# 3) 提交前自检（已挂成 pre-commit，提交时自动跑）
./shared/scripts/check-secrets.sh .

# 4) 数据盘软链是否正常
./shared/scripts/verify-mounts.sh
```

> 开机 Wi‑Fi 自愈脚本（解决冷启动后搜不到 Wi‑Fi）：`shared/scripts/wifi-boot-fix.sh`、`install-wifi-boot-fix.sh`、`uninstall-wifi-boot-fix.sh`，完整用法见 `shared/docs/wifi-boot-fix.md`。
>
> macOS 26 Tahoe 专项修复脚本：`shared/scripts/install-forbidden-itlwm-tahoe.sh`（Wi‑Fi）、`shared/scripts/install-ioaudiohda-tahoe.sh`（声卡）和 `shared/scripts/install-intel-bluetooth-tahoe.sh`（蓝牙），说明分别见 `shared/docs/forbidden-itlwm-tahoe.md`、`shared/docs/ioaudiohda-tahoe.md`、`shared/docs/intel-bluetooth-tahoe.md`。
>
> OpenCanopy 引导主题切换脚本：`shared/scripts/install-opencore-theme.sh`（默认 `Blackosx\BsxDarkFenceBlue1`），说明见 `shared/docs/opencore-theme.md`。两份 `config.plist` 的 `Misc → Boot → PickerVariant` 已指向该主题，`PickerAttributes=17`。
>
> OpenCore 启动菜单 `NO NAME` / `EFI` 无效项修复脚本：`shared/scripts/fix-opencore-picker-ghost.sh`（检查/补齐 `EFI/Boot/.contentVisibility` 与 `.contentFlavour`），说明见 `shared/docs/opencore-picker-ghost.md`；支持 `--check` 只检查。

### 16.4 新增一台机器

1. `cp shared/templates/machine.yaml machines/<新目录>/machine.yaml`，按实际硬件改
2. 建 `common/` 放 ACPI、文档；每个支持的系统版本建 `macos-<版本>-<代号>/`，跑 `export-machine-snapshot.sh machines/<新目录>/<系统版本目录> /Volumes/EFI/EFI/OC` 生成 config 并同步 ACPI
3. 手写机器 `README.md` 和各版本目录下的 `kexts/MANIFEST.md`
4. 在 `machines/INDEX.md` 加一行
5. 提交后打 tag，如 `git tag -a <机型缩写>-2026.12.20 -m "稳定配置"` 再 `git push origin <tag>`

### 16.5 脱敏红线（本次踩过）

- **SMBIOS 四件套**（SystemSerialNumber / MLB / SystemUUID / ROM）一律替换为 `REDACTED` / 6 字节全零。理由：共用同一组序列号会让 iMessage、Find My 互相干扰，甚至触发账号风控。
- **kext 二进制不入库**：`itlwm.kext` 的 Info.plist 内嵌明文 SSID 和密码，一旦入库等于公开 Wi‑Fi 密码。
- **OC 日志不入库**：`opencore-*.txt` 会记录设备路径和部分 SMBIOS 值。
- **手册正文也可能泄密**：2026-12-07 首次推送时，本手册第 183 行写着真实热点名和密码，被发现后已清除并重建仓库历史。教训是——文档里的"举例"同样要按敏感信息处理。

### 16.6 回滚到某个能跑的版本

```bash
git log --oneline                          # 找到目标提交
git checkout <tag> -- machines/<目录>       # 只回滚这台机器的配置
git status && git commit -m "回滚到 <tag>"
```

### 16.7 变更记录（追加）

- 2026-12-07 14:50 建立公开仓库 `wangmingfa/hackintosh-1401`，首提交 + tag `macpro71-2026.12.07`
- 2026-12-07 15:05 修正 CI 误判 `kexts/MANIFEST.md` 为二进制
- 2026-12-07 15:20 清除手册第 183 行明文热点与密码，重建仓库历史后重新推送
- 2026-12-07 15:10 仓库迁移到数据盘 `Projects` 目录（原 `~/`）
- 2026-12-07 15:35 删除 `~/hackintosh-1401` 软链，统一走真实路径；家目录新增 `AGENTS.md`（项目目录约定 + 数据盘各文件夹用途）
- 2026-12-16 11:40 新增开机 Wi‑Fi 自愈脚本（`wifi-boot-fix`）：检测 + 修复、安装、卸载三个脚本入仓，说明见 `shared/docs/wifi-boot-fix.md`
- 2026-12-20 09:20 新增 macOS 26 Tahoe Wi‑Fi 修复记录与 `install-forbidden-itlwm-tahoe.sh`，说明见 `shared/docs/forbidden-itlwm-tahoe.md`
- 2026-12-20 09:58 新增 macOS 26 Tahoe 声卡修复脚本 `install-ioaudiohda-tahoe.sh`，说明见 `shared/docs/ioaudiohda-tahoe.md`
- 2026-12-20 10:30 新增 macOS 26 Tahoe 蓝牙修复脚本 `install-intel-bluetooth-tahoe.sh`，说明见 `shared/docs/intel-bluetooth-tahoe.md`
- 2026-12-20 10:05 配置按 macOS 版本拆分：`common/` 放公共 ACPI/文档，`macos-15-sequoia/` 与 `macos-26-tahoe/` 各自保存 config 与 kext 清单
- 2026-12-20 OpenCanopy 主题改用 `Blackosx\BsxDarkFenceBlue1`，新增 `install-opencore-theme.sh` 与 `shared/docs/opencore-theme.md`
- 2026-12-20 20:52 新增 OpenCore 启动菜单 `NO NAME` / `EFI` 无效项修复：补齐 `EFI/Boot/.contentVisibility`（`Disabled`）与 `.contentFlavour`，新增 `fix-opencore-picker-ghost.sh` 与 `shared/docs/opencore-picker-ghost.md`，并更新第 3、14.5、16.3 节
