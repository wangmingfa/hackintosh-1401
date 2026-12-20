#!/bin/bash
# 在 macOS 26 Tahoe 上更新 Intel AX210 蓝牙驱动：
#   将 OpenIntelWireless 2.4.0 的 IntelBluetoothFirmware / IntelBTPatcher
#   替换为支持 Tahoe 的 lshbluesky 2.5.4 版本，并修正蓝牙相关 NVRAM 变量。
#
# 可用环境变量覆盖：
#   ZIP          IntelBluetooth 压缩包路径，默认 ~/Downloads/IntelBluetooth-2.5.4-RELEASE.zip
#   EFI_DEV      启动盘 EFI 分区标识（如 diskXsY），默认自动检测
#   EFI_ROOT     EFI 挂载点，默认自动读取实际挂载位置（通常为 /Volumes/EFI）
#   BACKUP_ROOT  EFI 备份目录，默认 ~/EFI-backups
#   PYTHON       python3 可执行文件，默认自动查找
set -euo pipefail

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
ZIP="${ZIP:-$USER_HOME/Downloads/IntelBluetooth-2.5.4-RELEASE.zip}"
BACKUP_ROOT="${BACKUP_ROOT:-$USER_HOME/EFI-backups}"
EFI_DEV="${EFI_DEV:-$(detect_efi_dev || true)}"
EFI_ROOT="${EFI_ROOT:-}"

if [ ! -f "$ZIP" ]; then
  echo "找不到压缩包：$ZIP"
  echo "请用 ZIP=/path/to/IntelBluetooth-2.5.4-RELEASE.zip 指定，或把文件放到默认路径。"
  exit 1
fi
if [ -z "$EFI_DEV" ]; then
  echo "无法自动检测启动盘的 EFI 分区，请用 EFI_DEV=diskXsY 指定。"
  exit 1
fi

STAGE="$(mktemp -d /tmp/intel-bt-install.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
unzip -qo "$ZIP" -d "$STAGE"

FW_SRC="$STAGE/IntelBluetoothFirmware.kext"
BT_SRC="$STAGE/IntelBTPatcher.kext"
for k in "$FW_SRC" "$BT_SRC"; do
  if [ ! -f "$k/Contents/Info.plist" ] || [ ! -d "$k/Contents/MacOS" ]; then
    echo "压缩包结构不符合预期，缺少：$(basename "$k")"
    exit 1
  fi
done

FW_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$FW_SRC/Contents/Info.plist")"
BT_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$BT_SRC/Contents/Info.plist")"
FW_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$FW_SRC/Contents/Info.plist")"
BT_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$BT_SRC/Contents/Info.plist")"
echo "待安装版本：IntelBluetoothFirmware ${FW_VER} (${FW_ID})，IntelBTPatcher ${BT_VER} (${BT_ID})"
if [ "$FW_VER" != "2.5.4" ] || [ "$BT_VER" != "2.5.4" ]; then
  echo "警告：压缩包版本与预期 2.5.4 不一致，将继续安装已检查到的版本。"
fi

if ! diskutil info "$EFI_DEV" 2>/dev/null | grep -q "Mounted: *Yes"; then
  diskutil mount "$EFI_DEV" >/dev/null
fi
if [ -z "$EFI_ROOT" ]; then
  EFI_ROOT="$(diskutil info "$EFI_DEV" 2>/dev/null | awk -F': *' '$1 ~ /Mount Point/ {print $2; exit}')"
fi
CFG="$EFI_ROOT/EFI/OC/config.plist"
KEXT_DIR="$EFI_ROOT/EFI/OC/Kexts"
if [ -z "$EFI_ROOT" ] || [ ! -f "$CFG" ]; then
  echo "未找到 ${EFI_ROOT:-EFI 挂载点}/EFI/OC/config.plist，请确认 EFI_DEV=${EFI_DEV}"
  exit 1
fi

BK="$BACKUP_ROOT/EFI-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
ditto "$EFI_ROOT/EFI" "$BK/EFI"
echo "已备份原 EFI 到：$BK/EFI"

for name in IntelBluetoothFirmware.kext IntelBTPatcher.kext; do
  rm -rf "$KEXT_DIR/$name"
done
ditto "$FW_SRC" "$KEXT_DIR/IntelBluetoothFirmware.kext"
ditto "$BT_SRC" "$KEXT_DIR/IntelBTPatcher.kext"
chmod 755 "$KEXT_DIR"/IntelBluetoothFirmware.kext/Contents/MacOS/* \
          "$KEXT_DIR"/IntelBTPatcher.kext/Contents/MacOS/* 2>/dev/null || true
chown -R root:wheel "$KEXT_DIR/IntelBluetoothFirmware.kext" "$KEXT_DIR/IntelBTPatcher.kext"
xattr -cr "$KEXT_DIR/IntelBluetoothFirmware.kext" "$KEXT_DIR/IntelBTPatcher.kext" 2>/dev/null || true

PY="${PYTHON:-}"
if [ -z "$PY" ]; then
  for cand in /usr/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
    if [ -x "$cand" ]; then PY="$cand"; break; fi
  done
fi
if [ -z "$PY" ]; then
  echo "未找到 python3，无法安全修改 config.plist。请先安装 Xcode Command Line Tools：xcode-select --install"
  exit 1
fi

"$PY" - "$CFG" <<'PY'
import plistlib, sys
p = sys.argv[1]
with open(p, 'rb') as f:
    d = plistlib.load(f)

# 确保两个 Intel 蓝牙 kext 已启用，且不与 Injector 冲突
adds = d.setdefault('Kernel', {}).setdefault('Add', [])
for k in adds:
    if k.get('BundlePath') == 'IntelBluetoothInjector.kext':
        k['Enabled'] = False
for bundle in ('IntelBTPatcher.kext', 'IntelBluetoothFirmware.kext'):
    found = False
    for k in adds:
        if k.get('BundlePath') == bundle:
            k['Enabled'] = True
            found = True
            break
    if not found:
        adds.append({
            'Arch': 'Any',
            'BundlePath': bundle,
            'Comment': 'Intel BT Tahoe 2.5.4',
            'Enabled': True,
            'ExecutablePath': 'Contents/MacOS/' + bundle[:-5],
            'MaxKernel': '',
            'MinKernel': '',
            'PlistPath': 'Contents/Info.plist',
        })

# 修正 OpenCore 注入的蓝牙 NVRAM 变量，并在每次启动时清理旧值
guid = '7C436110-AB2A-4BBB-A880-FE41995C9F82'
add = d.setdefault('NVRAM', {}).setdefault('Add', {}).setdefault(guid, {})
add['bluetoothExternalDongleFailed'] = b'\x00'
add['bluetoothInternalControllerInfo'] = b'\x00' * 14
delete = d['NVRAM'].setdefault('Delete', {}).setdefault(guid, [])
for key in ('bluetoothExternalDongleFailed', 'bluetoothInternalControllerInfo'):
    if key not in delete:
        delete.append(key)

with open(p, 'wb') as f:
    plistlib.dump(d, f)
PY

plutil -lint "$CFG" >/dev/null
echo "已更新 IntelBluetoothFirmware ${FW_VER}、IntelBTPatcher ${BT_VER}，并修正蓝牙 NVRAM 配置。"
echo "备份目录：$BK"
ls -ld "$KEXT_DIR"/IntelBluetoothFirmware.kext "$KEXT_DIR"/IntelBTPatcher.kext
echo
echo "下一步：重启电脑，然后在终端运行以下命令验证："
echo "  kmutil showloaded | grep -iE 'IntelBluetoothFirmware|IntelBTPatcher|BlueToolFixup'"
echo "  nvram -p | grep -i bluetooth"
echo "  system_profiler SPBluetoothDataType | head -25"
echo "回滚：把 $BK/EFI 整个复制回 $EFI_ROOT/EFI 覆盖后重启。"