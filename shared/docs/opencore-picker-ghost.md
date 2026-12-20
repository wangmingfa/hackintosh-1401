# 修复 OpenCore 启动菜单多出的 `NO NAME` / `EFI` 无效项

## 现象

OpenCore 启动菜单里除了 macOS、Windows、Recovery 等正常条目外，还多出一个名为 `NO NAME` 或 `EFI` 的通用硬盘图标；选中后可能直接回到菜单或启动失败。

这不是多出来的 macOS / Windows 系统，也不是 Windows 的 ESP 分区文件造成的，**通常是 OpenCore 自己的 `EFI/Boot/BOOTx64.EFI` 被当成普通外部引导项扫描出来了**。

## 原因

OpenCore 从 0.8.8 开始，官方发行版的 `EFI/BOOT/` 目录带有两个隐藏文件：

- `.contentVisibility`：内容为 ASCII `Disabled`，告诉 OpenCore 不把自己的 `BOOTx64.EFI` 显示为通用引导项；
- `.contentFlavour`：内容为 `OpenCore`，用于图标/种类识别。

如果升级 OpenCore 或手工维护 EFI 时只复制了 `BOOTx64.EFI`、`OC/` 目录，漏掉了 `EFI/Boot/` 下的隐藏文件，启动菜单就会出现 `NO NAME` 或 `EFI` 这类无效项。

> 注意：`EFI/OC/.contentVisibility` 和 `EFI/Boot/.contentVisibility` 不是同一个作用范围；`OC/` 里那份通常用于隐藏 `OpenCore.efi` 自身，`Boot/` 里这份才用于隐藏 `BOOTx64.EFI` 自动条目。

## 排查

挂载启动盘 EFI 后检查：

```bash
sudo diskutil mount diskXsY          # diskXsY 替换为启动盘 EFI 分区
ls -la /Volumes/EFI/EFI/Boot
```

正常情况下应该能看到 `.contentVisibility` 和 `.contentFlavour`。也可以直接查看内容：

```bash
xxd /Volumes/EFI/EFI/Boot/.contentVisibility
# 期望看到：Disabled

xxd /Volumes/EFI/EFI/Boot/.contentFlavour
# 期望看到：OpenCore
```

如果缺少 `.contentVisibility`，或内容不是 `Disabled`，基本就是这个原因。

## 一键检查 / 修复

```bash
cd /path/to/hackintosh-1401    # 换成你本机的仓库路径
sudo ./shared/scripts/fix-opencore-picker-ghost.sh --check   # 只检查
sudo ./shared/scripts/fix-opencore-picker-ghost.sh           # 检查并修复
```

脚本会：

1. 自动定位并挂载启动盘 EFI 分区（也可用 `EFI_DEV=diskXsY` 指定）；
2. 检查 `EFI/Boot/.contentVisibility` 和 `EFI/Boot/.contentFlavour`；
3. 需要修改时先把整个 `EFI/` 备份到 `~/EFI-backups/EFI-YYYYMMDD-HHMMSS/`；
4. 补齐缺失或错误的内容，并校验写入结果；
5. 如果 EFI 是脚本挂载的，结束时自动卸载。

可选环境变量：

```bash
sudo EFI_DEV=diskXsY EFI_ROOT=/Volumes/EFI BACKUP_ROOT="$HOME/EFI-backups" \
  ./shared/scripts/fix-opencore-picker-ghost.sh
```

- `EFI_DEV`：EFI 分区标识，默认自动检测启动盘；
- `EFI_ROOT`：已挂载的 EFI 路径，默认自动挂载；
- `BACKUP_ROOT`：备份根目录，默认 `~/EFI-backups`。

## 手动修复

```bash
sudo diskutil mount diskXsY
printf 'Disabled' | sudo tee /Volumes/EFI/EFI/Boot/.contentVisibility >/dev/null
printf 'OpenCore' | sudo tee /Volumes/EFI/EFI/Boot/.contentFlavour >/dev/null
sync
sudo diskutil unmount diskXsY
```

写入时不要多出换行符；用上面的 `printf ... | sudo tee` 或 `xxd` 确认文件都是 8 字节即可。

## 为什么不是删 `BOOTx64.EFI`

`EFI/Boot/BOOTx64.EFI` 是 OpenCore 的引导桩，BIOS/UEFI 正是通过它进入 OpenCore，**不能删**。`.contentVisibility = Disabled` 只影响 OpenCore Picker 是否把它列为可选条目，不影响正常引导流程。

## 与其他分区的 `NO NAME` 区分

如果补完隐藏文件后仍有多余条目，再检查其他分区是否也有 `EFI/BOOT/BOOTx64.EFI`：

```bash
diskutil list
# 逐个挂载可疑的 EFI / FAT 分区，只读检查
sudo diskutil mount readOnly diskXsY
find "/Volumes/NO NAME" -maxdepth 4 -iname 'BOOTX64.EFI' 2>/dev/null
sudo diskutil unmount diskXsY
```

- 旧系统残留的 EFI 分区：确认无用后可以备份再清理，或在对应 `EFI/Boot/` 里加 `.contentVisibility = Disabled`；
- Windows 的 ESP：不要直接删除 `EFI/Microsoft` 或 `BOOTx64.EFI`，优先确认是否只是缺少隐藏文件；
- 卷标确实不好看：可以用 `diskutil rename` 改名，但改名只是改显示名称，不会消除重复条目。

## 回滚

脚本修复前会备份整个 `EFI/`。需要回滚时，把备份目录里的 `EFI/` 覆盖回挂载的 `/Volumes/EFI/EFI/`，重启即可。