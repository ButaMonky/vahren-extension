# #1905 原作式の技：次の部品へ目標を渡す

## 何をしたか
- 原作（Vahren.exe の次の部品を出す処理 0x54DCA0）を読み、次の部品へ目標を渡す条件を原作どおりにした。
  - 次の部品の homing が 0 でない、または今の部品の send_target・joint_skill が on のとき、今の目標を渡し、その方へ向けて出す。
  - そうでなければ、当たって出したときは当たった相手、それ以外は目標なし。向きは今の弾の進む向き。
- 今までの Ex は、いつも目標を渡し、向きはいつも今の弾の進む向きだった。そのため send_target の技（例：一度飛んでから敵へ向き直る技）が敵の方へ向かなかった。
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.24。

## 決めたこと
- 原作の send_image_degree（絵の向きで次を出す）は、Ex の弾が絵の向きを別に持たないので今回は入れていない。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ の classic_shot_test（#1905 の 4 件を追加） | すべて ok |
| 回帰：check_classic*・check_issue_18*・check_issue_19*・check_battle_checkpoint*・check_vt*・check_on_hit_status・check_combat_skill* | 失敗 0 |
