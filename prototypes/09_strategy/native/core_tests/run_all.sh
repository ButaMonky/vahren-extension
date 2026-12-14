#!/bin/bash
# C++ の戦闘の単体試験（core_tests）を全部組み立てて回す。
# 使い方：prototypes/09_strategy/native で  bash core_tests/run_all.sh
# 戦闘の計算のファイル（battle_*.cpp・classic_core.cpp）は、増えても自動で拾う。
cd "$(dirname "$0")/../core" || exit 1
SRCS=$(ls battle_*.cpp classic_core.cpp)
OUT=$(mktemp -d)
FLAGS="-std=c++17 -O2 -fno-fast-math -ffp-contract=off -I."
# 戦闘の計算は先に1回だけ組み立て（並列）、各試験はつなぐだけにする
OBJS=""
for f in $SRCS; do OBJS="$OBJS $OUT/${f%.cpp}.o"; (g++ $FLAGS -c "$f" -o "$OUT/${f%.cpp}.o" || touch "$OUT/BUILD_FAILED") & done
wait
if [ -e "$OUT/BUILD_FAILED" ]; then echo "戦闘の計算の組み立てに失敗"; rm -rf "$OUT"; exit 1; fi
pass=0; fail=0
for t in ../core_tests/*_test.cpp; do
	name=$(basename "$t" .cpp)
	if ! g++ $FLAGS "$t" $OBJS -o "$OUT/$name" 2>"$OUT/$name.err"; then
		echo "組み立て失敗 $name"; head -5 "$OUT/$name.err"; fail=$((fail+1)); continue
	fi
	if "$OUT/$name" >"$OUT/$name.log" 2>&1; then
		echo "ok   $name（$(grep -c '^ok' "$OUT/$name.log") 件）"; pass=$((pass+1))
	else
		echo "NG   $name"; grep '^NG' "$OUT/$name.log" | head -5; fail=$((fail+1))
	fi
done
rm -rf "$OUT"
echo "成功 $pass・失敗 $fail"
[ $fail -eq 0 ]
