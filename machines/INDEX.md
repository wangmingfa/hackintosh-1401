# 机器索引

每台机器一个目录，目录名规则：`<SMBIOS机型小写>-<CPU>-<显卡缩写>`，便于一眼看出硬件，也能区分同一仓库里的多套配置。

同一台机器如果多个 macOS 版本都需要维护，在机器目录下按系统版本建子目录（如 `macos-15-sequoia/`、`macos-26-tahoe/`），每个子目录放该版本专用的 `config.plist` 和 `kexts/MANIFEST.md`；不区分系统版本的 ACPI、文档等放在 `common/` 共享。

| 目录 | SMBIOS | CPU | 显卡 | 系统 | OpenCore | 状态 | 最后验证 |
|---|---|---|---|---|---|---|---|
| [macpro7-1-i5-9400f-gtx1660ti](macpro7-1-i5-9400f-gtx1660ti/) | MacPro7,1 | i5-9400F | GTX 1660 Ti | macOS 15.8.3 / 26.7.4 | DBG-109-2026-10-21 | 稳定 | 2026-12-20 |

## 新增一台机器怎么做

1. 复制 `../shared/templates/machine.yaml`，按实际硬件改
2. 建目录 `machines/<新目录名>/`，把 ACPI、文档等公共文件放 `common/`
3. 每个支持的系统版本建一个 `macos-<大版本>-<代号>/` 子目录，放该版本脱敏后的 `config.plist` 和 `kexts/MANIFEST.md`
4. 表格里加一行
5. 目录名重复时，在末尾加序号或主板型号区分，例如 `macpro7-1-i5-9400f-gtx1660ti-b460m`

## 同一台机器改配置了怎么办

- **换硬件（主板/显卡/网卡）**：新建一个机器目录，不要覆盖老目录
- **只是调参 / 升级 kext**：直接改对应系统版本目录下的文件，用 git commit 记录变化；跨版本公共文件改 `common/`；建议打 tag，例如 `macpro71-2026.12.20-tahoe`
  这样任何时候都能签出到"某个版本能跑"的状态：`git checkout <tag> -- machines/<机器目录>`