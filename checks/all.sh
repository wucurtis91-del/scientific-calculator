#!/bin/sh
# 全部检查一起跑。要装 Xcode、Node 和 Python 3，不用模拟器
cd "$(dirname "$0")" || exit 1
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
for n in calc modes desk language; do (node $n.cjs > "$out/$n" 2>&1; echo $? > "$out/$n.code") & done
(python3 quadrature.py > "$out/quadrature" 2>&1; echo $? > "$out/quadrature.code") &
wait
bad=0
for n in calc modes desk language quadrature; do
  code=$(cat "$out/$n.code"); [ "$code" = 0 ] || bad=1
  echo "== $n (exit $code)"; tail -n 25 "$out/$n"
done
exit $bad
