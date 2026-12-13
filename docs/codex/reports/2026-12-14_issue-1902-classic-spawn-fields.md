# #1902 原作式の技：弾の出し方の残りの欄

## 何をしたか
- 原作（Vahren.exe の弾を作る処理 0x547FC0）を読み、start_degree_type・random_space・wait_time2 を効かせ、start_random_degree の幅を原作どおり ±半分にした。
- far（6475 個の技が持つ）は、range_min が 0 なら 1px にするだけ（原作 0x59D02F）。中心が重なるほど近いときだけ使わない。
- 原作の角度は画面の反時計回りが＋だったので、Ex で使うときに符号を変えるようにした（今までは左右が逆に出ていた）。
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.23。

## 決めたこと（相談の代わりに理由を残す）
- start_degree_type を書いていない部品は原作の既定 0（乱数で左右）にした。原作のデータは型 1 をわざわざ書いている技が多く、既定が 1 でないことと合う。
- random_space の range への寄せは、range 0 のとき寄せない（仮）。Ex の range 0 は「射程なし」として扱っているため。
- 型 6 の「左を向いている」は Ex の向きの x が負のときにした（原作の 8 方向の番号 5〜7 との対応は未確認）。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ の classic_shot_test（#1902 の 7 件を追加、swing の向きを原作に合わせて直した） | すべて ok |
| check_issue_1902_classic_spawn（新しい） | 4 / 失敗 0 |
| 回帰：check_classic*・check_issue_18*・check_battle_checkpoint*・check_vt*・check_on_hit_status・check_combat_skill* | 失敗 0 |

## 残り
- rush_degree の並べ方の向き（原作の符号）を確かめる。
