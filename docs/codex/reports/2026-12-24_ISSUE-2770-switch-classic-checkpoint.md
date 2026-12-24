# #2770 地図を切り替えた後の途中保存で、原作式の技が戻らない

## 再現
新しい試験 `tests/check_issue_2770_switch_classic.gd`（自作の弓兵1人＋固い的、原作式の技1つ、戦闘中に地図切替）で再現した。
修正前は vt・ex の両方で、地図を切り替えた後の保存を別の戦闘で読み戻すと「保存された部隊・移動・技の状態を読めません。」で断られた
（弾が飛んでいる保存も、弾の無い保存も）。ex で弾の無い保存が読めた場合も、読み戻した後に技を撃たなかった。

## 原因
途中保存には原作式の技の表（部品・つなぎ・兵種ごとの技の番号）が入らない。地図切替の後の保存を読むときは、
開始時の状態から新しい計算（`_checkpoint_candidate`）を作り直すが、その新しい計算に技の表を登録し直していなかった。

## 直し方
- 原作式の技を C++ に登録する呼び出し（部品・つなぎ・技・兵種の技・ほかの技・突撃・gun_delay）を `_classic_call` に通し、呼び出しを記録する。
- 途中保存の準備（`prepare_checkpoint`）の時点までの記録を開始時の情報に入れ、新しい計算を作るときに同じ順で繰り返す（同じ番号の表になる）。
- 途中で足した型の技は、これまでどおり型を足し直すときに登録される。gun_delay の名前の番号の表も新しい計算へ渡す（レビューの指摘）。保存形式は変えていない。

## 試験（Linux、Godot 4.7.2 headless）
- check_issue_2770_switch_classic 18/0（修正前は 11/7）
- check_issue_2672_learn_skills 68/0、check_issue_2530_checkpoint 16/0、check_battle_checkpoint 26/0、check_durable_map_switch 37/0、
  check_checkpoint_objects 16/0、check_classic_summon 20/0、check_classic_lua 62/0、check_issue_2243_classic_summon_flash 22/0、
  check_classic_afterhit 16/0、check_summon_options 55/0、check_battle_rewind・check_battle_event_entry 終了コード0
- check_summon_options の終了時の「leaked」警告は修正前の基準でも同じ。

## 残り
- 途中保存に入らない型の欄のうち、原作式の技以外（押し合いの半径・逃げる・召喚の上限など）は #2817 に分けた。
- 試験はほかの技（alternates）・突撃・gun_delay・つなぎ（next）を通る場面までは確かめていない（同じ記録の仕組みで登録し直す）。
