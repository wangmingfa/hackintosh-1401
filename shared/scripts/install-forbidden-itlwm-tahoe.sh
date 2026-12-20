#!/bin/bash
# 将 EFI 中的 ForbiddenItlwm 替换为 0.8.0-alpha.1 Tahoe 版本（适用于 macOS 26）
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "请使用 sudo 运行：sudo $0"
  exit 1
fi

ZIP="/Volumes/Share/黑苹果/ForbiddenItlwm-0.8.0-alpha.1-Tahoe.zip"
EFI_DEV="disk1s1"
BACKUP_ROOT="/Volumes/Data/AppData/EFI-backups"

if [ ! -f "$ZIP" ]; then
  echo "找不到压缩包：$ZIP"
  exit 1
fi

STAGE="$(mktemp -d /tmp/forbidden-tahoe.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
unzip -qo "$ZIP" -d "$STAGE"

INFO="$STAGE/ForbiddenItlwm.kext/Contents/Info.plist"
BIN="$STAGE/ForbiddenItlwm.kext/Contents/MacOS/ForbiddenItlwm"
if [ ! -f "$INFO" ] || [ ! -f "$BIN" ]; then
  echo "压缩包结构不符合预期"
  exit 1
fi
VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO")"
ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INFO")"
echo "待安装版本：$VER ($ID)"

if [ ! -f /Volumes/EFI/EFI/OC/config.plist ]; then
  diskutil mount "$EFI_DEV" >/dev/null
fi
EFI_ROOT="/Volumes/EFI"
CFG="$EFI_ROOT/EFI/OC/config.plist"
KEXT_DIR="$EFI_ROOT/EFI/OC/Kexts"
if [ ! -f "$CFG" ]; then
  echo "未找到 $CFG，请确认 EFI 分区"
  exit 1
fi

BK="$BACKUP_ROOT/EFI-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
ditto "$EFI_ROOT/EFI" "$BK/EFI"
echo "已备份原 EFI 到：$BK/EFI"

# 替换 kext
rm -rf "$KEXT_DIR/ForbiddenItlwm.kext"
ditto "$STAGE/ForbiddenItlwm.kext" "$KEXT_DIR/ForbiddenItlwm.kext"
chmod 755 "$KEXT_DIR/ForbiddenItlwm.kext/Contents/MacOS/ForbiddenItlwm"
xattr -cr "$KEXT_DIR/ForbiddenItlwm.kext" 2>/dev/null || true

# 确保 OpenCore config 启用了新 kext，且旧的 itlwm.kext 没有启用
/usr/bin/python3 - "$CFG" <<'PY'
import plistlib, sys
p = sys.argv[1]
with open(p, 'rb') as f:
    d = plistlib.load(f)
adds = d.setdefault('Kernel', {}).setdefault('Add', [])
entry = None
for k in adds:
    if k.get('BundlePath') == 'ForbiddenItlwm.kext':
        entry = k
        break
if entry is None:
    entry = {
        'Arch': 'Any',
        'BundlePath': 'ForbiddenItlwm.kext',
        'Comment': 'ForbiddenItlwm 0.8.0-alpha.1 Tahoe',
        'Enabled': True,
        'ExecutablePath': 'Contents/MacOS/ForbiddenItlwm',
        'MaxKernel': '',
        'MinKernel': '',
        'PlistPath': 'Contents/Info.plist',
    }
    adds.append(entry)
entry['Enabled'] = True
entry['ExecutablePath'] = 'Contents/MacOS/ForbiddenItlwm'
entry['PlistPath'] = 'Contents/Info.plist'
for k in adds:
    if k.get('BundlePath') == 'itlwm.kext':
        k['Enabled'] = False
with open(p, 'wb') as f:
    plistlib.dump(d, f)
PY

plutil -lint "$CFG" >/dev/null
echo "已更新 $KEXT_DIR/ForbiddenItlwm.kext 并校验 config.plist。"
echo "备份目录：$BK"
ls -ld "$KEXT_DIR"/ForbiddenItlwm.kext "$KEXT_DIR"/itlwm.kext 2>/dev/null || true