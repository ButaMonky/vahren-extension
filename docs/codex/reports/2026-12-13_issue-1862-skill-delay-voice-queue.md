# #1862 原作式の技の delay（使った後の待ち）と、台詞の声を1人ずつ鳴らす

## 何をしたか
- 原作式の技の欄 `delay` を戦闘で効くようにした。技を使えたら、撃ち手は delay＋1 回の行動のあいだ、どの技も使わない（解析資料 §5.1）。
  - C++：`Unit::classic_wait`。`classic_gun_start` で入口の部品の delay＋1 を入れ、`classic_gun_tick` で gun_delay と一緒に減らし、`classic_gun_waiting` で見る（待っている間は、技を使わずにゲージだけ使う）。旧方式でも、待ちが残っていれば減らす。
  - 途中保存：版35の中に `classic_wait` を足した（版は上げない）。
- 台詞の声を列で1人ずつ順に鳴らすようにした（解析資料 §23.5、研究リポ PR #19）。
  - `scripts/line_voice_queue.gd`：鳴っている人の新しい声は足さない。待っている人の声は入れ替える。待てるのは3人まで（Ex の決まり、仮：古い台詞の声が遅れて鳴り続けないように）。
  - `scripts/main.gd`：台詞の出来事で列に入れ、毎コマ `update()`。やり直しで空にする。

## 確かめたこと
- `tests/check_issue_1862_skill_delay.gd`：7 passed, 0 failed（技1つで撃つ回が減る、待っている間は2つ目も使わない、2つ目の技の delay も撃ち手の待ちになる、途中保存で残る、新方式でも効く）。
- `tests/check_issue_1862_line_voice_queue.gd`：12 OK, 0 NG。
- `tests/check_classic_gun_delay.gd`：12 passed, 0 failed。
- 原作式の技・召喚・途中保存・新方式の試験を一通り回した（結果は PR に書く）。

## 残り
- 列の長さの上限は原作では見当たらない（静的）。3人は仮。
- 割り込みの道（原作 0x4034D9、第4引数 1）を通る台詞は未確認で、作っていない。
- Linux の .so の作り直し。
