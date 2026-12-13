# #1909 原作式の技：弾の絵の回す角度のずれ（d360_adj）

## 何をしたか
- 原作（Vahren.exe 0x54D5C1、読み込みは 0x59D6A5 で 度 × π/180）を読み、d360 で回す絵に d360_adj を足して描くようにした。
- 原作の角度は反時計回りが＋なので、Ex では引く。見た目だけの変更。
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.25。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| check_classic_shot_looks（2 件を追加） | 46 / 失敗 0 |
| check_classic_skill | 159 / 失敗 0 |
