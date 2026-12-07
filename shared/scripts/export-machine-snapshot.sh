#!/usr/bin/env bash
# 从已挂载的 ESP 导出一份"可公开"的机器快照：config 脱敏 + ACPI + 文档，不含任何二进制
# 用法: ./export-machine-snapshot.sh <machine目录> <已挂载ESP路径>
# 例:   ./export-machine-snapshot.sh machines/macpro7-1-i5-9400f-gtx1660ti /Volumes/EFI/EFI/OC
set -euo pipefail

MACHINE_DIR="${1:?用法: export-machine-snapshot.sh <machine目录> <ESP的EFI/OC路径>}"
OC_DIR="${2:?}"
[ -d "$MACHINE_DIR" ] || { echo "机器目录不存在: $MACHINE_DIR"; exit 1; }
[ -f "$OC_DIR/config.plist" ] || { echo "未找到 $OC_DIR/config.plist（ESP 挂载了吗？）"; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "1/3 脱敏 config.plist"
"$SCRIPT_DIR/scrub-config.sh" "$OC_DIR/config.plist" "$MACHINE_DIR/config.plist"

echo "2/3 同步 ACPI"
if [ -d "$OC_DIR/ACPI" ]; then
  rm -rf "$MACHINE_DIR/acpi"
  mkdir -p "$MACHINE_DIR/acpi"
  find "$OC_DIR/ACPI" -name '*.aml' -exec cp {} "$MACHINE_DIR/acpi/" \;
  echo "    $(ls "$MACHINE_DIR/acpi" | wc -l | tr -d ' ') 个 SSDT"
else
  echo "    ACPI 目录不存在，跳过"
fi

echo "3/3 对照 kext 版本"
if [ -f "$MACHINE_DIR/kexts/MANIFEST.md" ] && [ -d "$OC_DIR/Kexts" ]; then
  echo "    当前 ESP 内 kext 版本："
  for k in "$OC_DIR"/Kexts/*.kext; do
    [ -d "$k" ] || continue
    printf "      %-26s %s\n" "$(basename "$k")" \
      "$(plutil -p "$k/Contents/Info.plist" 2>/dev/null | awk -F'"' '/CFBundleVersion/{print $4; exit}')"
  done
  echo "    与 MANIFEST.md 逐行比对，不一致就手工更新清单"
fi

echo ""
echo "完成。提交前记得跑 ./shared/scripts/check-secrets.sh"
