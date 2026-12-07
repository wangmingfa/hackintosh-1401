# 敏感信息与脱敏说明

本仓库是公开仓库，目的是让同配置的人少走弯路。为此对原始 EFI 做了三类处理。

## 1. SMBIOS 身份信息已全部脱敏

| 字段 | 原始值 | 仓库中的值 |
|---|---|---|
| `PlatformInfo.Generic.SystemSerialNumber` | 真实序列号 | `REDACTED` |
| `PlatformInfo.Generic.MLB` | 真实主板序列号 | `REDACTED` |
| `PlatformInfo.Generic.SystemUUID` | 真实 UUID | `REDACTED` |
| `PlatformInfo.Generic.ROM` | 真实 MAC 派生值 | `000000000000` |

**为什么要脱敏**：这四项合起来是这台机器在苹果体系里的身份。公开会导致：
- 别人可以直接冒用你的设备身份注册 iMessage / Find My
- 多人共用同一组 SN，会触发苹果的设备冲突检查，双方都受影响
- 一旦被用于黑产批量注册，你自己账号也会被风控

**你要怎么用自己的**：
1. 用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 生成与你机型对应的序列号（本仓库机型为 `MacPro7,1`）
2. 填回 `config.plist` 的 `PlatformInfo → Generic`
3. 用 OpenCore 官方 `macserial` 或 OpenCore Configurator 校验格式
4. **不要**在任何公开渠道贴出自己的 SN / MLB / UUID

## 2. kext 二进制不入库

原因有二：

1. **体积**：`Kexts/` 目录 37MB，会让仓库每次提交膨胀；用 `kexts/MANIFEST.md` 记录版本 + 官方下载地址，可精确复原。
2. **内含敏感数据**：`itlwm.kext` 的 `Info.plist` 里有 `WiFiConfig` 节点，**明文存放 SSID 和 Wi‑Fi 密码**。虽然本机已改用 `ForbiddenItlwm` 并在 config 里禁用了 `itlwm`，但文件只要入库就等于泄露密码。

同理，以下内容一律不入库：`OpenCore.efi`、`Drivers/`、`Resources/`、OC 日志 `opencore-*.txt`（日志会记录设备路径和部分 SMBIOS 值）。

## 3. 未公开的个人/设备标识

- 本机分区 UUID、卷 UUID 属于设备指纹，仓库中仅保留少量用于排障说明（若你介意可自行替换）
- 不含 Apple ID、iCloud 账号、任何账号密码
- 不含 SSID 和 Wi‑Fi 密码

## 提交前自检

仓库自带 `shared/scripts/check-secrets.sh`，会扫描上述敏感值模式。建议挂成 git pre-commit hook：

```bash
ln -sf ../../shared/scripts/check-secrets.sh .git/hooks/pre-commit
```

GitHub 侧建议开启 **Secret scanning + Push protection**（Settings → Code security），双保险。

## 如果你要 fork

1. 先跑 `shared/scripts/check-secrets.sh` 确认没有夹带自己的敏感值
2. 用 `shared/scripts/scrub-config.sh` 重新生成一份脱敏配置
3. 换个机器目录名（不要复用 `machines/` 下已有目录，避免混淆）
