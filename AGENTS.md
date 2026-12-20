# hackintosh-1401 仓库约定（写给 AI Agent 与贡献者）

## 路径写法：禁止本机专属路径

本仓库是公开仓库，供其他人对照和抄配置。文档示例、脚本和注释里**不要写维护者本机的专属路径**，例如：

- `/Volumes/Data/Projects/...`（个人数据盘上的仓库路径）
- `/Volumes/Share/...`（个人共享盘）
- `/Volumes/Data/AppData/...`（个人应用数据目录）
- `/Users/<个人用户名>/...`

统一改用读者能看懂的占位写法：

| 场景 | 写法 |
|---|---|
| 仓库根目录 | `/path/to/hackintosh-1401`，并注明「换成你本机的仓库路径」，或者直接写相对路径 `./shared/scripts/...` |
| 用户主目录 | `~/Downloads`、`~/EFI-backups` 等（说明「默认」即可） |
| 数据盘上的通用位置 | `<数据盘>/Projects/hackintosh-1401` |
| 其他需要用户替换的输入 | `/path/to/ForbiddenItlwm-0.8.0-alpha.1-Tahoe.zip`、`diskXsY` |

脚本里禁止写死个人路径、分区号、用户名：

- 路径通过环境变量覆盖，并给出通用默认值：
  - `ZIP`：默认 `~/Downloads/ForbiddenItlwm-0.8.0-alpha.1-Tahoe.zip`
  - `BACKUP_ROOT`：默认 `~/EFI-backups`
  - `EFI_DEV`：默认自动检测启动盘的 EFI 分区
  - `EFI_ROOT`：默认 `/Volumes/EFI`
  - `DATA_DIR`：默认 `/Volumes/Data`
- 需要用原用户名/家目录时用 `$USER`、`$SUDO_USER` 等变量，不要写具体值。
- 文档中写命令前如需要切换目录，用 `cd /path/to/hackintosh-1401    # 换成你本机的仓库路径`。

**例外**：`machines/<机器目录>/` 下描述该台机器自身硬件与磁盘布局的档案（如卷名 `Data`、挂载点 `/Volumes/Data`、`/Volumes/EFI`、`disk1s1` 等）属于机器配置事实，可以保留。

## 提交前检查

```bash
# 不应再有维护者本机专属路径（AGENTS.md 自身是规则说明，排除）
grep -rn --exclude=AGENTS.md --exclude-dir=.git "/Volumes/Data/Projects\|/Volumes/Share\|AppData\|/Users/" .
./shared/scripts/check-secrets.sh .
```