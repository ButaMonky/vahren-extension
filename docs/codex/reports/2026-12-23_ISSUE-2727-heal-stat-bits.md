# #2727 回復の演出だけ出てHPが戻らない

## 原因
回復で足し引きするもの（`add2` の並び）は「ビット」（1桁ずつを印に使う整数）にして、GDScript から C++ へ渡す。並びの印は 2^24 で、体力の印は最下位。つなぎ役（`native/godot/battle_native_classic.cpp`）がこの整数を単精度の小数に通していたため、2^24+1 が 2^24 に丸められ、体力の印だけが消えていた。

## 直し方
`stat` だけは整数のまま範囲を確かめて受け取る。戦闘の計算・保存の形は変えていない。同梱の Linux `.so` と Windows `.dll` は `tools/build_native.sh` で作り直した。

## 確かめたこと
- `tests/check_classic_heal.gd` に `hp,all`・`hp,mp`・`hp` の3件を追加。直す前は3件とも失敗、直した後は 10 成功 / 0 失敗。
- `check_classic_heal_stat` 9 成功 / 0 失敗。
- 照合値の試験7本と `check_save_additive` が終了コード 0。
- Windows の実機での起動は未確認。
