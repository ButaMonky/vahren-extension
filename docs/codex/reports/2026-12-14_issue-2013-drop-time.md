# #2013 time を書かない落ちる弾・上がる弾が消えない

## 何が起きていたか
原作式の技で、動きの型が落ちる型（throw・arc・下へ落ちる drop）か上がる drop の弾が、`time` を書いていないと戦場に残り続けることがあった。
- 相殺（offset）や当たり直し（hard）の落ちる弾は、「まだ役目がある」として消されなかった。
- 上がる drop の弾は、高さに着いた後に終わる手立てが無かった。

## 原作の決まり（静的な読み取り）
- 技の欄 `time` は、書いていないと 0（欄を読む関数 0x4647D0 の既定。Skill +0x2B0）。
- 落ちる型（Skill +0x46）・drop（+0x48）の弾は、落ちた（上がりきった）後、経過が time を超えたら終わる（0x54C1D2・0x54C26C・0x54C53A）。

## 直したこと
- `native/core/classic_core.cpp`：`time` を書かない落ちる型・drop は `time` を 0 として扱う（`life_time`）。上がる drop は高さ `height` に着いたコマを覚え（`landed`）、そこから数える。`time` を書いた上がる drop は今までどおり。
- 上がる drop の出始めに `landed` を 0 にしていたのをやめた（ほかで使っていない）。

## 確かめたこと
- `tests/check_issue_2013_drop_time.gd`：8 成功。当たり直す落ちる drop・上がる drop が着いた後に残らず next_last を出す。time を書いた上がる drop は time で終わる。
- `native/core_tests/classic_shot_test.cpp`（g++ 単体）：ALL OK（#2013 の2件を足した）。
- check_determinism（cb28a9fe94cc8b20 のまま）、check_classic_motion 13、check_classic_skill 165、check_issue_1800_hakushin_stuck 10、check_battle_checkpoint 26、check_checkpoint_after_switch 19、check_battle_hooks 110：すべて成功。

## 残り
- time を書いた長く続く弾（例：time 99999）は、原作どおり長く残る。撃った人が倒れたときに原作の弾が消えるかは、まだ読めていない（未確認）。
