#!/usr/bin/env bash
# 检查五个标准目录是否已软链到数据盘，以及数据盘是否在位
# 用法: ./verify-mounts.sh
# 数据盘卷默认挂载在 /Volumes/Data，卷名不同时可覆盖：
#   DATA_DIR=/Volumes/<数据盘卷名> ./verify-mounts.sh
set -uo pipefail

DATA="${DATA_DIR:-/Volumes/Data}"
FAIL=0

echo "数据盘: $DATA"
if [ ! -d "$DATA" ]; then
  echo "✗ 数据盘未挂载，先插好硬盘再检查"
  exit 1
fi
df -h "$DATA" | tail -1
echo ""

for d in Downloads Documents Pictures Movies Music; do
  p="$HOME/$d"
  if [ -L "$p" ]; then
    target=$(readlink "$p")
    if [ -d "$p" ] && [ "$target" = "$DATA/$d" ]; then
      echo "✓ ~/$d -> $target"
    else
      echo "✗ ~/$d 软链目标异常: $target"
      FAIL=1
    fi
  else
    echo "✗ ~/$d 不是软链（仍在系统盘）"
    FAIL=1
  fi
done

echo ""
if [ "$FAIL" -eq 0 ]; then
  echo "软链全部正常"
else
  echo "有异常，修复方式见维护手册第 15 节"
  exit 1
fi
