# hackintosh-1401

> 黑苹果（OpenCore）配置与维护手册合集。仓库名里的 `1401` 是**维护 U 盘的卷标**，不是某一台机器的编号 —— 所有黑苹果主机共用这张盘，所以名字沿用了它。

## 这个仓库解决什么问题

1. **换盘 / 重装 / 升级时不用从零回忆**：每台机器的 EFI 结构、kext 顺序、boot-args、踩过的坑都写下来。
2. **同配置的人可以直接抄**：公开仓库，配置脱敏后可用，省掉试错时间。
3. **多台机器并存**：每台机器一个目录，互不干扰，长期可追溯。

## 仓库结构

```
├─ machines/              每台机器一个目录
│  ├─ INDEX.md            机器索引表（先看这个）
│  └─ <机器目录>/
│     ├─ machine.yaml     结构化元数据（机型/CPU/GPU/系统/OC 版本/状态）
│     ├─ README.md        这台机器怎么配的、现状、已知问题
│     ├─ config.plist     已脱敏的 OpenCore 配置
│     ├─ acpi/            SSDT
│     ├─ kexts/           MANIFEST.md（版本 + 下载地址，不含二进制）
│     └─ docs/            这台机器的维护手册
├─ shared/
│  ├─ scripts/            脱敏、密钥自检、快照导出、软链校验、开机 Wi‑Fi 自愈
│  ├─ docs/               专题说明（如 [开机 Wi‑Fi 自愈脚本](shared/docs/wifi-boot-fix.md)）
│  └─ templates/          新增机器时的模板
└─ .github/workflows/     校验（plist 合法性 + 敏感值扫描）
```

## 机器列表

见 [`machines/INDEX.md`](machines/INDEX.md)。目前：

| 机器 | 机型 | CPU | GPU | 状态 |
|---|---|---|---|---|
| wmf的Mac Pro | MacPro7,1（伪装） | i5-9400F | GTX 1660 Ti | 稳定 |

## 我该怎么用这份配置

1. 按 `machines/INDEX.md` 找到和自己硬件最接近的那台
2. 读它的 `README.md`，确认 CPU / GPU / 网卡 / 无线网卡对得上
3. `kexts/MANIFEST.md` 按表下载对应版本 kext，按给定顺序放进 `EFI/OC/Kexts/`
4. 用 `config.plist` 作模板，**把 SMBIOS 换成自己的**（见下）
5. 不要整份复制粘贴后直接开机，先读该机器的"已知问题"一节

## ⚠️ 脱敏与安全约定

- 所有 `SystemSerialNumber` / `MLB` / `SystemUUID` / `ROM` 已替换为 `REDACTED`
- **不要照抄仓库里的 SMBIOS**：序列号是人手一份的"设备身份证"，多台设备共用同一组会导致 iMessage / Find My / Apple ID 异常，甚至触发账号风控。用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 按你的机型生成自己的一组。
- 仓库**不包含**任何 kext 二进制。其中一个 kext（itlwm）内部会明文存放 Wi‑Fi SSID 和密码，所以二进制一律不入库，只记录版本和下载地址。
- 详细说明见 [`SECURITY.md`](SECURITY.md)。

## 许可

- `docs/`、`scripts/`、`config/*.plist` 采用 MIT（见 `LICENSE`）
- 引用的 kext、OpenCore 等二进制各自遵循其上游许可，本仓库不重新分发
