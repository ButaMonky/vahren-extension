# #1923 原作式の技：カットイン（cutin）

## 何をしたか
- 原作（Vahren.exe 0x4210A0・0x423600）を読み、cutin の言葉（type・y・zoom・stop・wake_time・alpha・phantom・slide・trans・inflate・nopic）と既定値を調べた。
- 技の部品が出たとき、使った人の一枚絵を使った人と反対の側に出す画面（scripts/battle_cutin.gd）を作った。
- stop のカットインが出ている間は、main.gd が戦闘の刻みを進めない（原作は出始めに止め、消えるときに戻す）。
- C++ は部品の cutin（番号）を持ち、出た刻みに EV_CLASSIC_CUTIN を出す。途中保存に残る（版35）。
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.28。

## 仮のところ
- 留まる長さ（wake_time）の後に薄くなって消える順、1コマ＝1/60 秒、残像（phantom）は描かない。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| tests/check_issue_1923_classic_cutin.gd（新規） | 17 件すべて通過 |
| C++ の classic_shot_test（#1923 の 2 件を追加） | すべて ok |
| check_classic*・check_issue_18*・19*・途中保存・golden・main・巻き戻しなど（Windows DLL を作り直して） | すべて通過 |
