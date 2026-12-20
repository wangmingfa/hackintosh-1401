#!/bin/bash
# 安装 OpenCore OpenCanopy 引导主题并写入 PickerVariant（默认 Blackosx\BsxDarkFenceBlue1）
# 用法: sudo ./install-opencore-theme.sh
# 可选环境变量（同时兼容 THEME_* 覆盖）:
#   THEME_VENDOR  主题厂商目录（默认: Blackosx）
#   THEME_NAME    主题名称目录（默认: BsxDarkFenceBlue1）
#   THEME_URL     主题源码压缩包地址（默认固定到已验证提交）
#   THEME_SHA256  压缩包 SHA-256（默认固定值；改为空字符串可跳过校验）
#   THEME_TARBALL 已下载的主题压缩包路径（设置后不再联网下载，仍需校验 SHA-256）
#   THEME_DIR     已解压的主题目录（设置后不再下载，需指向包含 .icns 的目录）
#   BACKUP_ROOT   原 EFI 备份根目录（默认: ~/EFI-backups）
#   EFI_DEV       EFI 分区标识，如 diskXsY（默认自动检测启动盘的 EFI 分区）
#   EFI_ROOT      已挂载的 EFI 卷路径（默认: /Volumes/EFI）
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "请使用 sudo 运行：sudo $0"
  exit 1
fi

if [ -n "${SUDO_USER:-}" ]; then
  USER_HOME="$(eval echo "~${SUDO_USER}")"
else
  USER_HOME="$HOME"
fi

THEME_VENDOR="${THEME_VENDOR:-Blackosx}"
THEME_NAME="${THEME_NAME:-BsxDarkFenceBlue1}"
THEME_URL="${THEME_URL:-https://github.com/blackosx/BsxDarkFenceBlue1/archive/d033830a17aafe097188ad4c32c74ad176cc2885.tar.gz}"
THEME_SHA256="${THEME_SHA256-4fe9056a32d287ebec436714a97df1f9177ece8fad7b988e0788f8059ea67cd0}"
BACKUP_ROOT="${BACKUP_ROOT:-$USER_HOME/EFI-backups}"
EFI_ROOT="${EFI_ROOT:-/Volumes/EFI}"
PICKER_VARIANT="${THEME_VENDOR}\\${THEME_NAME}"

STAGE="$(mktemp -d /tmp/oc-theme.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT

# 1. 准备主题目录（优先使用 THEME_DIR，否则下载并校验固定版本压缩包）
if [ -n "${THEME_DIR:-}" ]; then
  if [ ! -d "$THEME_DIR" ]; then
    echo "找不到主题目录：$THEME_DIR"
    exit 1
  fi
  SRC_THEME="$THEME_DIR"
else
  if [ -n "${THEME_TARBALL:-}" ]; then
    if [ ! -f "$THEME_TARBALL" ]; then
      echo "找不到主题压缩包：$THEME_TARBALL"
      exit 1
    fi
    TARBALL="$THEME_TARBALL"
    echo "使用本地主题压缩包：$TARBALL"
  else
    TARBALL="$STAGE/theme.tar.gz"
    echo "下载主题：$THEME_URL"
    curl -fLsS --retry 3 --retry-delay 2 --connect-timeout 15 --max-time 180 "$THEME_URL" -o "$TARBALL"
  fi
  if [ -n "$THEME_SHA256" ]; then
    ACTUAL_SHA256="$(shasum -a 256 "$TARBALL" | awk '{print $1}')"
    if [ "$ACTUAL_SHA256" != "$THEME_SHA256" ]; then
      echo "主题压缩包校验失败：期望 ${THEME_SHA256}，实际 $ACTUAL_SHA256"
      exit 1
    fi
    echo "主题压缩包校验通过：$ACTUAL_SHA256"
  fi
  mkdir -p "$STAGE/extract"
  tar -xzf "$TARBALL" -C "$STAGE/extract"
  SRC_THEME="$(find "$STAGE/extract" -type d -path "*/${THEME_VENDOR}/${THEME_NAME}" | head -1)"
  if [ -z "$SRC_THEME" ]; then
    echo "压缩包中未找到 ${THEME_VENDOR}/${THEME_NAME} 目录"
    exit 1
  fi
fi
echo "待安装主题：${PICKER_VARIANT}（${SRC_THEME}）"

# 2. 校验主题图标完整性
REQUIRED_ICONS="Apple.icns AppleRecv.icns Background.icns Cursor.icns HardDrive.icns Left.icns Right.icns Selected.icns Selector.icns ShutDown.icns Restart.icns Tool.icns Windows.icns"
for icon in $REQUIRED_ICONS; do
  if [ ! -f "$SRC_THEME/$icon" ]; then
    echo "主题缺少必要图标：$icon"
    exit 1
  fi
done

# 3. 定位并挂载 EFI
if [ ! -f "$EFI_ROOT/EFI/OC/config.plist" ]; then
  if [ -z "${EFI_DEV:-}" ]; then
    BOOT_WHOLE="$(diskutil info / | awk -F: '/Part of Whole/ {gsub(/^ +| +$/, "", $2); print $2; exit}')"
    if [ -n "$BOOT_WHOLE" ]; then
      # APFS 启动卷在合成盘上，需追溯到物理磁盘再找 EFI 分区
      PHYS_STORE="$(diskutil info "$BOOT_WHOLE" 2>/dev/null | awk -F: '/APFS Physical Store/ {gsub(/^ +| +$/, "", $2); print $2; exit}')"
      if [ -n "$PHYS_STORE" ]; then
        BOOT_WHOLE="${PHYS_STORE%s*}"
      fi
      EFI_DEV="$(diskutil list "$BOOT_WHOLE" 2>/dev/null | awk '/EFI/ {print $NF; exit}')"
    fi
  fi
  if [ -z "${EFI_DEV:-}" ]; then
    echo "未找到 $EFI_ROOT/EFI/OC/config.plist，且无法自动识别 EFI 分区；请用 EFI_DEV=diskXsY 指定"
    exit 1
  fi
  diskutil mount "$EFI_DEV" >/dev/null
fi

CFG="$EFI_ROOT/EFI/OC/config.plist"
if [ ! -f "$CFG" ]; then
  echo "未找到 ${CFG}，请确认 EFI 分区"
  exit 1
fi

# 4. 备份整个 EFI
BK="$BACKUP_ROOT/EFI-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
ditto "$EFI_ROOT/EFI" "$BK/EFI"
echo "已备份原 EFI 到：$BK/EFI"

# 5. 复制主题文件到 Resources/Image/<Vendor>/<Name>
THEME_PARENT="$EFI_ROOT/EFI/OC/Resources/Image/$THEME_VENDOR"
THEME_TARGET="$THEME_PARENT/$THEME_NAME"
mkdir -p "$THEME_PARENT"
rm -rf "$THEME_TARGET"
ditto "$SRC_THEME" "$THEME_TARGET"
xattr -cr "$THEME_TARGET" 2>/dev/null || true
echo "已写入主题目录：$THEME_TARGET"

# 6. 更新 PickerMode / PickerVariant，保留 PickerAttributes 并确保最低 17（自定义图标 + 鼠标支持）
/usr/bin/python3 - "$CFG" "$PICKER_VARIANT" <<'PY'
import plistlib, sys

cfg_path, variant = sys.argv[1], sys.argv[2]
with open(cfg_path, 'rb') as f:
    d = plistlib.load(f)

boot = d.setdefault('Misc', {}).setdefault('Boot', {})
boot['PickerMode'] = 'External'
boot['PickerVariant'] = variant
attrs = boot.get('PickerAttributes', 17)
try:
    attrs = int(attrs)
except (TypeError, ValueError):
    attrs = 17
if (attrs & 0x11) != 0x11:
    attrs |= 0x11
boot['PickerAttributes'] = attrs

with open(cfg_path, 'wb') as f:
    plistlib.dump(d, f, fmt=plistlib.FMT_XML, sort_keys=False)
PY

plutil -lint "$CFG" >/dev/null
echo "已更新 ${CFG}：PickerVariant=$PICKER_VARIANT"
echo "主题文件数：$(find "$THEME_TARGET" -maxdepth 1 -type f | wc -l | tr -d ' ')"
echo "备份目录：$BK"
echo "重启后即可看到新主题；如需恢复，把备份目录里的 EFI 覆盖回 $EFI_ROOT/EFI 即可。"