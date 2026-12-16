#!/bin/bash
# 开机后检测 ForbiddenItlwm 是否进入“Wi-Fi 打开但扫描不到任何网络”的状态。
# 若异常，则关闭再打开 Wi-Fi 尝试恢复，最多重试 3 次。
set -u

IFACE="${WIFI_FIX_IFACE:-en0}"
MAX_RETRIES="${WIFI_FIX_RETRIES:-3}"
LOG="${WIFI_FIX_LOG:-/var/log/wifi-boot-fix.log}"
CHECK_ONLY=0
DRY_RUN=0

case "${1:-}" in
  --check-only) CHECK_ONLY=1 ;;
  --dry-run) DRY_RUN=1 ;;
esac

log() {
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') [wifi-boot-fix] $*"
  printf '%s\n' "$line"
  { printf '%s\n' "$line" >> "$LOG"; } 2>/dev/null || true
}

wifi_power_state() {
  /usr/sbin/networksetup -getairportpower "$IFACE" 2>/dev/null
}

wifi_network_count() {
  local out
  out="$(/usr/sbin/system_profiler SPAirPortDataType 2>/dev/null)" || { printf '0\n'; return; }
  printf '%s\n' "$out" | grep -c "PHY Mode:" || true
}

wifi_healthy() {
  local count
  count="$(wifi_network_count)"
  log "检测结果：可见 Wi-Fi 网络条目数 = ${count:-0}"
  [ "${count:-0}" -gt 0 ]
}

if [ "$CHECK_ONLY" = "1" ]; then
  log "手动检测：power=$(wifi_power_state)"
  wifi_healthy
  exit $?
fi

# 开机后延迟 10 秒开始
sleep 10

# 等待网络接口就绪（最多约 30 秒）
ready=0
for _ in $(seq 1 15); do
  if /usr/sbin/networksetup -getairportpower "$IFACE" >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 2
done
if [ "$ready" != "1" ]; then
  log "等待接口 $IFACE 就绪超时，跳过。"
  exit 0
fi

state="$(wifi_power_state)"
case "$state" in
  *": On"*) ;;
  *)
    log "Wi-Fi 当前不是开启状态（${state:-未知}），跳过检测。"
    exit 0
    ;;
esac

if wifi_healthy; then
  log "启动检测正常，无需修复。"
  exit 0
fi

for i in $(seq 1 "$MAX_RETRIES"); do
  log "第 ${i}/${MAX_RETRIES} 次修复：关闭 Wi-Fi"
  if [ "$DRY_RUN" = "1" ]; then
    log "[dry-run] networksetup -setairportpower $IFACE off"
  else
    /usr/sbin/networksetup -setairportpower "$IFACE" off >>"$LOG" 2>&1 || true
  fi
  sleep 3

  log "第 ${i}/${MAX_RETRIES} 次修复：打开 Wi-Fi"
  if [ "$DRY_RUN" = "1" ]; then
    log "[dry-run] networksetup -setairportpower $IFACE on"
  else
    /usr/sbin/networksetup -setairportpower "$IFACE" on >>"$LOG" 2>&1 || true
  fi
  sleep 6

  if wifi_healthy; then
    log "第 ${i} 次修复后 Wi-Fi 已恢复正常。"
    exit 0
  fi
done

log "连续 ${MAX_RETRIES} 次修复后仍未检测到网络，停止重试。"
exit 1