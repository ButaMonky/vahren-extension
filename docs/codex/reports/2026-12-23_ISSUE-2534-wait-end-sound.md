# #2534 待ちのある弾が、待ち終わりにも効果音を鳴らす

## 原因
原作は、弾を出すときの効果音を「wait_time が 0 のとき」に鳴らし（0x582006）、通常の更新で待ちが終わったときにもう一度鳴らす（0x54BA38）。wait_time=0 でも wait_time2 の抽選で待ちが出た弾は、生成と待ち終わりの2回になる。Ex は生成時の1回だけだった。

## 直し方
`native/core/classic_core.cpp` に `sound_again_at_wait_end` を足し、wait_time=0・wait_time2≠0・音あり・連射1発・召喚でない・plain（collision/afterdeath で出た弾＝原作の簡易の更新に近い扱い）でない弾は、待ちが 0 になった更新でもう一度音を要求する。抽選で待ちが 0 になった弾は生成時の1回だけ。待ちの計算・弾の数・乱数の消費は変えていない。既存の `vt_sound_at_wait_end`（待ち終わりだけ鳴らす印）はそのまま。

## 確かめたこと
- `native/core_tests/issue_2534_wait_end_sound_test.cpp` を追加（2回・抽選で待ち0・W2=0・音なし・連射の5件）。C++ 単体試験は 30 成功 / 1 失敗（`classic_battle_test` の召喚の位置、変更前からの失敗）。
- check_classic_sound 11、check_classic_line 19、check_classic_chain_summon 31、check_classic_pair_next 10、check_radial_clock・check_determinism・check_effects 成功。
- 同梱の `.so`／`.dll` は作り直した。
- 未確認：連射・明示の正の wait_time と組み合わせた場合への一般化、簡易戦闘、原作の実際の音の再生。カンマ区切りの音候補は #2536。
