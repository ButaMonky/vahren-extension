# #1976 原作式の技：direct（roll・on）と offset_on

## したこと
- 原作を解析した（仕様 CLASSIC-SKILL.md §2.32）。
- `classic_skill.gd`：`d360_on`（d360＝on か direct＝roll）。offset_on を offset＝on と同じに渡す。
- `classic_shot_looks.gd`：direct＝roll でも飛ぶ向きに絵を回す。
- `classic_status.gd`：属性の強さを原作の計算にした（direct ならその数、足した結果を 1〜9 に収め、±100 で 10・0。最大のまま下げない数なら変えない）。

## 確かめたこと
- check_classic_status（成功 15。−100 の期待は原作どおり「5 − 100 は 1」に直し、−105 で 0 を確かめる）
- check_issue_1915_classic_homing（成功 12）、check_classic_shot_looks、check_classic_skill（成功 163）

## 仮のところ
- direct＝on の弾の 8 方向の絵は、まだ1枚の絵を使う。
