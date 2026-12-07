#!/usr/bin/env bash
# 把 OpenCore config.plist 里的 SMBIOS 身份信息替换为占位值
# 用法: ./scrub-config.sh <源 config.plist> <输出路径>
set -euo pipefail

SRC="${1:?用法: scrub-config.sh <源 config.plist> <输出路径>}"
OUT="${2:?缺输出路径}"
[ -f "$SRC" ] || { echo "源文件不存在: $SRC"; exit 1; }

mkdir -p "$(dirname "$OUT")"
cp "$SRC" "$OUT"

# 用 plistlib 改：保留原文件格式（binary/xml），且能精确写入 6 字节全零 ROM
python3 - "$OUT" <<'PY'
import plistlib, sys

p = sys.argv[1]
with open(p, 'rb') as f:
    head = f.read(8)
    f.seek(0)
    fmt = plistlib.FMT_BINARY if head == b'bplist00' else plistlib.FMT_XML
    data = plistlib.load(f)

generic = data.setdefault('PlatformInfo', {}).setdefault('Generic', {})
generic['SystemSerialNumber'] = 'REDACTED'
generic['MLB'] = 'REDACTED'
generic['SystemUUID'] = 'REDACTED'
generic['ROM'] = b'\x00' * 6

with open(p, 'wb') as f:
    plistlib.dump(data, f, fmt=fmt)
PY

plutil -lint "$OUT" >/dev/null || { echo "生成的 plist 非法，已中止"; exit 1; }

echo "已脱敏: $OUT"
plutil -p "$OUT" | grep -E '"(SystemSerialNumber|MLB|SystemUUID|ROM)" =>'
