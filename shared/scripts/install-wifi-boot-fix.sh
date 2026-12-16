#!/bin/bash
# 安装开机 Wi-Fi 自愈 LaunchDaemon（需要 root 运行）
set -e

if [ "$(id -u)" -ne 0 ]; then
  echo "请使用 sudo 运行本脚本：sudo $0"
  exit 1
fi

SCRIPT_SRC="$(cd "$(dirname "$0")" && pwd)/wifi-boot-fix.sh"
PLIST_SRC="$(cd "$(dirname "$0")" && pwd)/com.wmf.wifi-boot-fix.plist"
SCRIPT_DST="/usr/local/sbin/wifi-boot-fix.sh"
PLIST_DST="/Library/LaunchDaemons/com.wmf.wifi-boot-fix.plist"

install -m 755 "$SCRIPT_SRC" "$SCRIPT_DST"
install -m 644 -o root -g wheel "$PLIST_SRC" "$PLIST_DST"

launchctl bootout system/com.wmf.wifi-boot-fix 2>/dev/null || true
launchctl bootstrap system "$PLIST_DST"
launchctl enable system/com.wmf.wifi-boot-fix

echo "已安装并加载：com.wmf.wifi-boot-fix"
echo "日志：/var/log/wifi-boot-fix.log"
echo "手动触发一次：sudo launchctl kickstart -k system/com.wmf.wifi-boot-fix"