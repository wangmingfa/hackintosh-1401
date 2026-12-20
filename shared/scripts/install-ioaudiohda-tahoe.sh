#!/bin/bash
# 在 macOS 26 Tahoe 上安装 IOAudioHDA 1.0.8，恢复主板板载声卡输出。
# AppleHDA.kext 在 Tahoe 已被移除，AppleALC 无法工作；IOAudioHDA 独立驱动 HDA 控制器和 codec。
#
# 可用环境变量覆盖：
#   ZIP          IOAudioHDA 压缩包路径，默认 ~/Downloads/IOAudioHDA-1.0.8.zip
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
ZIP="${ZIP:-$USER_HOME/Downloads/IOAudioHDA-1.0.8.zip}"
BACKUP_ROOT="${BACKUP_ROOT:-$USER_HOME/EFI-backups}"
EFI_DEV="${EFI_DEV:-$(detect_efi_dev || true)}"
EFI_ROOT="${EFI_ROOT:-}"

if [ ! -f "$ZIP" ]; then
  echo "找不到压缩包：$ZIP"
  echo "请用 ZIP=/path/to/IOAudioHDA-1.0.8.zip 指定，或把文件放到默认路径。"
  exit 1
fi
if [ -z "$EFI_DEV" ]; then
  echo "无法自动检测启动盘的 EFI 分区，请用 EFI_DEV=diskXsY 指定。"
  exit 1
fi

STAGE="$(mktemp -d /tmp/ioaudiohda-install.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
unzip -qo "$ZIP" -d "$STAGE"
KEXT_SRC="$(find "$STAGE" -maxdepth 3 -type d -name IOAudioHDA.kext | head -n 1)"
if [ -z "$KEXT_SRC" ] || [ ! -f "$KEXT_SRC/Contents/Info.plist" ] || [ ! -f "$KEXT_SRC/Contents/MacOS/IOAudioHDA" ]; then
  echo "压缩包结构不符合预期"
  exit 1
fi
VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$KEXT_SRC/Contents/Info.plist")"
ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$KEXT_SRC/Contents/Info.plist")"
echo "待安装版本：${VER} (${ID})"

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

# 安装 kext（保留原 AppleALC.kext 文件，仅停用配置，方便回滚）
rm -rf "$KEXT_DIR/IOAudioHDA.kext"
ditto "$KEXT_SRC" "$KEXT_DIR/IOAudioHDA.kext"
chmod 755 "$KEXT_DIR/IOAudioHDA.kext/Contents/MacOS/IOAudioHDA"
chown -R root:wheel "$KEXT_DIR/IOAudioHDA.kext"
xattr -cr "$KEXT_DIR/IOAudioHDA.kext" 2>/dev/null || true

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
adds = d.setdefault('Kernel', {}).setdefault('Add', [])
# 停用与 IOAudioHDA 冲突的声卡驱动
for k in adds:
    if k.get('BundlePath') in ('AppleALC.kext', 'VoodooHDA.kext', 'SimpleHDA.kext', 'HDAUniversal.kext'):
        k['Enabled'] = False
# 移除旧的 IOAudioHDA 条目（如果有）
adds[:] = [k for k in adds if k.get('BundlePath') != 'IOAudioHDA.kext']
entry = {
    'Arch': 'Any',
    'BundlePath': 'IOAudioHDA.kext',
    'Comment': 'IOAudioHDA 1.0.8 Tahoe',
    'Enabled': True,
    'ExecutablePath': 'Contents/MacOS/IOAudioHDA',
    'MaxKernel': '',
    'MinKernel': '',
    'PlistPath': 'Contents/Info.plist',
}
adds.append(entry)
with open(p, 'wb') as f:
    plistlib.dump(d, f)
PY

plutil -lint "$CFG" >/dev/null
echo "已安装 $KEXT_DIR/IOAudioHDA.kext，并在 config.plist 中启用 IOAudioHDA、停用 AppleALC。"
echo "备份目录：$BK"
ls -ld "$KEXT_DIR"/IOAudioHDA.kext "$KEXT_DIR"/AppleALC.kext 2>/dev/null || true
echo
echo "下一步：重启电脑，然后在终端运行以下命令验证："
echo "  kmutil showloaded | grep -i IOAudioHDA"
echo "  ioreg -l | grep -i IOAudioHDA"
echo "  system_profiler SPAudioDataType"
echo "回滚：把 $BK/EFI 整个复制回 $EFI_ROOT/EFI 覆盖后重启。"