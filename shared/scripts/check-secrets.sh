#!/usr/bin/env bash
# 提交前自检：拦截不该进公开仓库的内容
# 用法: ./check-secrets.sh [仓库根目录]
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "$0")/../.." && pwd)}"
cd "$ROOT" || exit 1
FAIL=0

say() { printf '%s\n' "$*"; }
bad() { printf '✗ %s\n' "$*"; FAIL=1; }
ok()  { printf '✓ %s\n' "$*"; }

say "仓库: $ROOT"
say ""

# 遍历所有版本的 config.plist（machines/<机器>/config.plist 或 machines/<机器>/<系统版本>/config.plist）
CONFIG_LIST="$(find machines -type f -name config.plist 2>/dev/null | sort)"
while IFS= read -r f; do
  [ -n "$f" ] || continue
  if plutil -lint "$f" >/dev/null 2>&1; then
    for k in SystemSerialNumber MLB SystemUUID; do
      v=$(plutil -extract "PlatformInfo.Generic.$k" raw -o - "$f" 2>/dev/null || true)
      case "$v" in
        ""|REDACTED) ok "$f $k 已脱敏" ;;
        *) bad "$f 的 $k 仍是真实值: ${v:0:4}****" ;;
      esac
    done
    rom=$(plutil -p "$f" | awk '/"ROM" =>/{print; exit}')
    if [ -z "$rom" ]; then
      say "（$f 无 ROM 字段，跳过）"
    elif printf '%s' "$rom" | grep -q 'bytes = 0x000000000000'; then
      ok "$f ROM 已置零（6 字节）"
    else
      bad "$f ROM 未置零: $rom"
    fi
  else
    bad "$f 不是合法 plist"
  fi
done <<< "$CONFIG_LIST"

if [ -z "$CONFIG_LIST" ]; then
  say "（提示：还没有 config.plist，SMBIOS 脱敏检查暂无对象）"
fi

# 2. 不许有 kext 二进制 / OC 二进制 / 日志
if find . -path ./.git -prune -o -name '*.kext' -print | grep -q .; then
  bad "发现 .kext 目录，二进制不能入库（itlwm 内含明文 Wi-Fi 密码）"
else
  ok "无 kext 二进制"
fi
for pat in 'EFI/OC/OpenCore.efi' 'opencore-*.txt' '*.efi'; do
  if find . -path ./.git -prune -o -name "$pat" -print | grep -q .; then
    bad "发现 $pat"
  fi
done

# 3. 明文 Wi-Fi 凭据（只查配置/kext 类文件，文档里提到关键词属正常）
WIFI_HITS=$(find . -path ./.git -prune -o -type f \
  \( -name '*.plist' -o -path '*/Kexts/*' -o -name 'Info.plist' \) -print 2>/dev/null)
if [ -n "$WIFI_HITS" ] && printf '%s\n' "$WIFI_HITS" | xargs grep -l -E 'WiFiConfig|password\s*=\s*"[^"]{6,}"' 2>/dev/null | grep -q .; then
  bad "发现可能的明文 Wi-Fi 配置"
else
  ok "无明文 Wi-Fi 配置"
fi

# 4. 大文件
BIG=$(find . -path ./.git -prune -o -type f -size +5M -print | head -5)
[ -z "$BIG" ] && ok "无超过 5MB 的文件" || bad "超过 5MB: $BIG"

# 5. 本地私有敏感词表（.secrets.local 已在 .gitignore 中）
if [ -f .secrets.local ]; then
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    if grep -rIl --exclude-dir=.git -F "$p" . 2>/dev/null | grep -q .; then
      bad "命中本地敏感词 (${p:0:3}***)"
    fi
  done < .secrets.local
  ok "本地敏感词表检查完成"
fi

say ""
if [ "$FAIL" -eq 0 ]; then
  say "全部通过，可以提交"
else
  say "存在问题，先修复再提交"
  exit 1
fi
