# #1919 原作式の技：落ちる向きの乱数（drop_degree2）

## 何をしたか
- 原作（Vahren.exe 0x549AF4）を読み、drop_degree2 が 0 でなければ落ちる向きを drop_degree〜drop_degree2 の乱数で1発ごとに決めるようにした。
- drop_degree の範囲を ±90 から ±360 に広げた（原作の値に 360 がある）。
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.27。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ の classic_shot_test（#1919 の 2 件を追加） | すべて ok |
| check_classic*・check_issue_18*・19*・途中保存・golden など（Windows DLL を作り直して） | すべて通過 |
