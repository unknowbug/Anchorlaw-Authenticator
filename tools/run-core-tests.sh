#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT="$ROOT/.tmp/coretest"
rm -rf "$OUT" && mkdir -p "$OUT"
cp "$ROOT/app/entry/src/main/ets/core/"*.ts "$OUT/"
# Node ESM 需要显式扩展名；ArkTS 用无扩展名 import。只在测试副本里改写。
sed -i -E "s|from '(\.\/[a-zA-Z0-9_-]+)'|from '\1.ts'|g" "$OUT"/*.ts
for t in "$ROOT/tools/tests/"*.mjs; do
  cp "$t" "$OUT/"
  (cd "$OUT" && node "$(basename "$t")")
done
