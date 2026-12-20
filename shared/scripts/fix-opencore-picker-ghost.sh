#!/bin/bash
# 检查并修复 OpenCore 0.8.8+ 启动菜单里多出的 "NO NAME" / "EFI" 无效引导项：
#   在启动盘 EFI 的 EFI/Boot 目录补齐隐藏文件：
#     .contentVisibility = Disabled（隐藏 OpenCore 自身 BOOTx64.EFI 生成的通用条目）
#     .contentFlavour    = OpenCore（缺失时补齐，已有自定义内容则保留）
#
# 用法:
#   sudo ./fix-opencore-picker-ghost.sh            # 检查并修复
#   sudo ./fix-opencore-picker-ghost.sh --check    # 只检查，不修改；需要修复时返回 1
#
# 可用环境变量覆盖：
#   EFI_DEV      启动盘 EFI 分区标识（如 diskXsY），默认自动检测
#   EFI_ROOT     已挂载的 EFI 路径，默认自动挂载 EFI_DEV 后读取实际挂载点
#   BACKUP_ROOT  EFI 备份目录，默认 ~/EFI-backups
set -euo pipefail

MODE="fix"
case "${1:-}" in
  "") ;;
  --check|-n) MODE="check" ;;
  -h|--help)
    echo "用法：sudo $0 [--check]"
    echo "环境变量：EFI_DEV=diskXsY EFI_ROOT=/Volumes/EFI BACKUP_ROOT=~/EFI-backups"
    exit 0
    ;;
  *)
    echo "未知参数：$1"
    echo "用法：sudo $0 [--check]"
    exit 2
    ;;
esac

if [ "$(id -u)" -ne 0 ]; then
  echo "请使用 sudo 运行：sudo $0"
  exit 1
fi

# sudo 下 ~ 会变成 root 家目录，优先取原用户家目录
get_user_home() {
  local home=""
  if [ -n "${SUDO_USER:-}" ]; then
    home="$(dscacheutil -q user -a name "${SUDO_USER}" 2>/dev/null | awk '/^dir: / {print $2; exit}')"
  fi
  if [ -z "$home" ]; then
    home="$HOME"
  fi
  printf '%s\n' "$home"
}

# 自动检测启动盘所在的 EFI 分区
detect_efi_dev() {
  local info phys whole
  info="$(diskutil info / 2>/dev/null || true)"
  phys="$(printf '%s\n' "$info" | awk -F': *' '$1 ~ /APFS Physical Store/ {print $2; exit}')"
  if [ -n "$phys" ]; then
    whole="$(diskutil info "$phys" 2>/dev/null | awk -F': *' '$1 ~ /Part of Whole/ {print $2; exit}')"
  else
    whole="$(printf '%s\n' "$info" | awk -F': *' '$1 ~ /Part of Whole/ {print $2; exit}')"
  fi
  if [ -z "$whole" ]; then
    return 1
  fi
  diskutil list "$whole" 2>/dev/null | awk '$2 == "EFI" {print $NF; exit}'
}

USER_HOME="$(get_user_home)"
BACKUP_ROOT="${BACKUP_ROOT:-$USER_HOME/EFI-backups}"
EFI_DEV="${EFI_DEV:-$(detect_efi_dev || true)}"
EFI_ROOT="${EFI_ROOT:-}"
MOUNTED_BY_US=0

cleanup() {
  if [ "$MOUNTED_BY_US" -eq 1 ] && [ -n "$EFI_DEV" ]; then
    diskutil unmount "$EFI_DEV" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

if [ -z "$EFI_ROOT" ]; then
  if [ -z "$EFI_DEV" ]; then
    echo "无法自动检测启动盘的 EFI 分区，请用 EFI_DEV=diskXsY 指定。"
    exit 1
  fi
  if ! diskutil info "$EFI_DEV" 2>/dev/null | grep -q "Mounted: *Yes"; then
    if ! diskutil mount "$EFI_DEV" >/dev/null; then
      echo "挂载 ${EFI_DEV} 失败；请确认分区存在且文件系统正常。"
      exit 1
    fi
    MOUNTED_BY_US=1
  fi
  EFI_ROOT="$(diskutil info "$EFI_DEV" 2>/dev/null | awk -F': *' '$1 ~ /Mount Point/ {print $2; exit}')"
fi

BOOT_DIR="${EFI_ROOT}/EFI/Boot"
CFG="${EFI_ROOT}/EFI/OC/config.plist"
if [ -z "$EFI_ROOT" ] || [ ! -f "$CFG" ]; then
  echo "未找到 ${EFI_ROOT:-EFI 挂载点}/EFI/OC/config.plist，请确认 EFI 分区或 EFI_ROOT 是否正确。"
  exit 1
fi
if [ ! -d "$BOOT_DIR" ]; then
  echo "未找到 ${BOOT_DIR}，请确认 EFI 分区结构。"
  exit 1
fi

VIS_FILE="${BOOT_DIR}/.contentVisibility"
FLAV_FILE="${BOOT_DIR}/.contentFlavour"

need_vis=0
if [ -f "$VIS_FILE" ]; then
  vis_value="$(tr -d ' \r\n' < "$VIS_FILE")"
  if [ "$vis_value" = "Disabled" ]; then
    echo "检查 ${VIS_FILE}：已配置 Disabled"
  else
    echo "检查 ${VIS_FILE}：当前为 '${vis_value}'，需要改为 Disabled"
    need_vis=1
  fi
else
  echo "检查 ${VIS_FILE}：缺失，需要创建（内容 Disabled）"
  need_vis=1
fi

need_flav=0
if [ -f "$FLAV_FILE" ]; then
  echo "检查 ${FLAV_FILE}：已存在，保持原内容"
else
  echo "检查 ${FLAV_FILE}：缺失，将创建（内容 OpenCore）"
  need_flav=1
fi

if [ "$need_vis" -eq 0 ] && [ "$need_flav" -eq 0 ]; then
  echo "配置已完整，OpenCore Picker 不会显示自身的通用 BOOTx64 引导项。"
  exit 0
fi

if [ "$MODE" = "check" ]; then
  echo "检测到需要修复的隐藏文件；运行 sudo $0 自动补齐。"
  exit 1
fi

BK="$BACKUP_ROOT/EFI-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
ditto "$EFI_ROOT/EFI" "$BK/EFI"
echo "已备份原 EFI 到：$BK/EFI"

if [ "$need_vis" -eq 1 ]; then
  printf 'Disabled' > "$VIS_FILE"
fi
if [ "$need_flav" -eq 1 ]; then
  printf 'OpenCore' > "$FLAV_FILE"
fi
sync

if [ "$(tr -d ' \r\n' < "$VIS_FILE")" != "Disabled" ]; then
  echo "写入 ${VIS_FILE} 失败，请检查分区是否只读。备份位于：$BK/EFI"
  exit 1
fi
if [ ! -f "$FLAV_FILE" ]; then
  echo "写入 ${FLAV_FILE} 失败，请检查分区是否只读。备份位于：$BK/EFI"
  exit 1
fi

echo "已补齐 EFI/Boot 隐藏文件。"
echo "重启后 OpenCore 菜单中不应再出现由自身 BOOTx64.EFI 生成的 NO NAME / EFI 条目。"
echo "回滚：把 $BK/EFI 复制回 $EFI_ROOT/EFI 后重启。"