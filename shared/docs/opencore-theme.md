# OpenCore OpenCanopy 主题：Blackosx\BsxDarkFenceBlue1

本仓库默认给本机配置选用 `Blackosx\BsxDarkFenceBlue1`：深色暗纹背景 + 青蓝色高亮，Windows、macOS、Recovery、安装盘和工具图标区分明显，适合 1920×1080 分辨率和双系统启动菜单。

## 主题来源

- 项目：<https://github.com/blackosx/BsxDarkFenceBlue1>
- 固定提交：`d033830a17aafe097188ad4c32c74ad176cc2885`
- 归档地址：`https://github.com/blackosx/BsxDarkFenceBlue1/archive/d033830a17aafe097188ad4c32c74ad176cc2885.tar.gz`
- SHA-256：`4fe9056a32d287ebec436714a97df1f9177ece8fad7b988e0788f8059ea67cd0`

主题目录解压后的结构是 `Blackosx/BsxDarkFenceBlue1/`，安装到 EFI 后对应：

```
EFI/OC/Resources/Image/Blackosx/BsxDarkFenceBlue1/
```

## 配置要求

当前配置已经满足，不需要改 `PickerMode` 或 `PickerAttributes`：

- `UEFI → Drivers` 启用 `OpenCanopy.efi`（版本需与 `OpenCore.efi` 一致）
- `Misc → Boot → PickerMode = External`
- `Misc → Boot → PickerAttributes = 17`（自定义图标 + 鼠标支持）
- `Misc → Boot → PickerVariant = Blackosx\BsxDarkFenceBlue1`

两份脱敏配置已写入该主题：

- `machines/macpro7-1-i5-9400f-gtx1660ti/macos-26-tahoe/config.plist`
- `machines/macpro7-1-i5-9400f-gtx1660ti/macos-15-sequoia/config.plist`

## 一键安装

```bash
cd /path/to/hackintosh-1401    # 换成你本机的仓库路径
sudo ./shared/scripts/install-opencore-theme.sh
```

脚本会：

1. 下载并校验固定提交的主题压缩包；
2. 自动定位并挂载启动盘 EFI；
3. 备份整个 `EFI/` 到 `~/EFI-backups/EFI-YYYYMMDD-HHMMSS/`；
4. 把主题复制到 `EFI/OC/Resources/Image/Blackosx/BsxDarkFenceBlue1/`；
5. 备份并更新 `EFI/OC/config.plist` 里的 `PickerVariant`，再用 `plutil -lint` 校验。

可选环境变量：

```bash
sudo BACKUP_ROOT="$HOME/EFI-backups" EFI_DEV=diskXsY \
  ./shared/scripts/install-opencore-theme.sh
```

- `THEME_VENDOR` / `THEME_NAME`：换成其他 OpenCanopy 主题时指定厂商和主题目录名。
- `THEME_URL` / `THEME_SHA256`：替换为其他主题的固定归档地址和校验值。
- `THEME_TARBALL`：使用已下载的主题压缩包，不再联网下载，但仍会校验 SHA-256。
- `THEME_DIR`：直接指定已解压的主题目录，不再联网下载。
- `EFI_ROOT`：已挂载的 EFI 路径，默认 `/Volumes/EFI`。

> plist 里的 `PickerVariant` 是不带转义的真实反斜杠：`Blackosx\BsxDarkFenceBlue1`；在 shell 中传参时要加单引号，避免被当成转义字符。

## 手动安装步骤

1. 挂载 EFI：

   ```bash
   diskutil list
   sudo diskutil mount diskXsY
   ```

2. 备份整份 EFI：

   ```bash
   cp -R /Volumes/EFI/EFI ~/Desktop/EFI-backup-$(date +%Y%m%d-%H%M)
   ```

3. 下载主题并解压：

   ```bash
   curl -fL -o /tmp/BsxDarkFenceBlue1.tar.gz \
     "https://github.com/blackosx/BsxDarkFenceBlue1/archive/d033830a17aafe097188ad4c32c74ad176cc2885.tar.gz"
   shasum -a 256 /tmp/BsxDarkFenceBlue1.tar.gz
   tar -xzf /tmp/BsxDarkFenceBlue1.tar.gz -C /tmp
   ```

4. 复制主题目录：

   ```bash
   mkdir -p /Volumes/EFI/EFI/OC/Resources/Image/Blackosx
   rm -rf /Volumes/EFI/EFI/OC/Resources/Image/Blackosx/BsxDarkFenceBlue1
   cp -R /tmp/BsxDarkFenceBlue1-d033830a17aafe097188ad4c32c74ad176cc2885/Blackosx/BsxDarkFenceBlue1 \
     /Volumes/EFI/EFI/OC/Resources/Image/Blackosx/
   ```

5. 修改 `/Volumes/EFI/EFI/OC/config.plist`：

   ```xml
   <key>PickerMode</key>
   <string>External</string>
   <key>PickerAttributes</key>
   <integer>17</integer>
   <key>PickerVariant</key>
   <string>Blackosx\BsxDarkFenceBlue1</string>
   ```

6. 校验 plist 后重启：

   ```bash
   plutil -lint /Volumes/EFI/EFI/OC/config.plist
   sudo diskutil unmount diskXsY
   ```

## 验证与回滚

- 重启后看到黑蓝暗纹背景、Windows 四格徽标和苹果图标即生效。
- 如果主题不显示，先检查：
  - `EFI/OC/Resources/Image/Blackosx/BsxDarkFenceBlue1/` 目录是否存在且包含 `.icns`；
  - `PickerVariant` 是否为 `Blackosx\BsxDarkFenceBlue1`；
  - `OpenCanopy.efi` 是否启用且版本与 OpenCore 匹配。
- 回滚：把安装脚本生成的备份目录里的 `EFI/` 覆盖回 `/Volumes/EFI/EFI/`，重启即可。

## 注意：多个 macOS 版本如何区分

主题只能按操作系统类型显示图标（macOS 苹果图标、Windows 徽标、Recovery/工具图标），不能自动区分 macOS 15 和 macOS 26。若启动菜单里有多个苹果图标，可以在各自的启动卷上设置不同卷名，或添加 `.contentDetails` 自定义显示名称。