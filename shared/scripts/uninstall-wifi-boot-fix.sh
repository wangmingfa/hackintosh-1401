#!/bin/bash
# 卸载开机 Wi-Fi 自愈 LaunchDaemon（需要 root 运行）
# 用法: sudo ./uninstall-wifi-boot-fix.sh [--purge-logs]
set -e

PURGE_LOGS=0
for arg in "$@"; do
  case "$arg" in
    --purge-logs) PURGE_LOGS=1 ;;
    -h|--help)
      echo "用法: sudo $0 [--purge-logs]"
      echo "  --purge-logs   同时删除日志 /var/log/wifi-boot-fix.log 和 wifi-boot-fix.err.log"
      exit 0
      ;;
    *)
      echo "未知参数: ${arg}（用 --help 查看用法）"
      exit 2
      ;;
  esac
done

if [ "$(id -u)" -ne 0 ]; then
  echo "请使用 sudo 运行本脚本：sudo $0"
  exit 1
fi

LABEL="com.wmf.wifi-boot-fix"
PLIST_DST="/Library/LaunchDaemons/${LABEL}.plist"
SCRIPT_DST="/usr/local/sbin/wifi-boot-fix.sh"
LOG_FILE="/var/log/wifi-boot-fix.log"
ERR_LOG_FILE="/var/log/wifi-boot-fix.err.log"

removed=0

# 1) 停止并移除已加载的服务（先按服务名 bootout，plist 删了也能停掉）
if launchctl print "system/${LABEL}" >/dev/null 2>&1; then
  launchctl bootout "system/${LABEL}" 2>/dev/null || true
  echo "已停止并移除服务：${LABEL}"
  removed=1
else
  echo "服务未在运行：${LABEL}"
fi

# 2) 删除 LaunchDaemon 配置
if [ -f "$PLIST_DST" ]; then
  rm -f "$PLIST_DST"
  echo "已删除：${PLIST_DST}"
  removed=1
else
  echo "未找到：${PLIST_DST}"
fi

# 3) 删除已安装的脚本
if [ -f "$SCRIPT_DST" ]; then
  rm -f "$SCRIPT_DST"
  echo "已删除：${SCRIPT_DST}"
  removed=1
else
  echo "未找到：${SCRIPT_DST}"
fi

# 4) 日志默认保留，加 --purge-logs 才删
if [ "$PURGE_LOGS" = "1" ]; then
  rm -f "$LOG_FILE" "$ERR_LOG_FILE"
  echo "已删除日志：${LOG_FILE} ${ERR_LOG_FILE}"
else
  echo "日志已保留：${LOG_FILE}（加 --purge-logs 可一并删除）"
fi

echo ""
if [ "$removed" = "1" ]; then
  echo "卸载完成。"
else
  echo "没有需要卸载的内容（可能本来就未安装）。"
fi