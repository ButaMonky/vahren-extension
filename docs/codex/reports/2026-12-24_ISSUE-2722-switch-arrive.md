# #2722 戦闘中の地図切替で、取り消した旧マップの移動が到着扱いになる

## 再現
新しい試験 `tests/check_issue_2722_switch_arrive.gd`（自作の台本と地図）。旧地図で `ai.move` した部隊が向かう途中で `switch_map` すると、
修正前は切替の次の刻みで `on_arrive` が呼ばれた（「arrive 0 61」）。その後に改めて動かした移動の到着と合わせて2回になっていた。

## 原因
C++ の地図切替（`Battle::switch_map`）は前の地図の移動の命令を「なし」に戻す。台本の移動の見張り（`battle_ai_script.gd` の `_check_moves`）は
命令が「なし」になった部隊を全部「着いた」と見なしていた。

## 直し方
- `BattleAiScript.map_switched()` を足し、`battle_sim.gd` の `switch_map` で C++ の切替の直後に呼ぶ。
- 台本の移動で動いていた部隊は、`on_arrive`・`on_move_timeout` を呼ばずに見張りから外し、着いたときと同じく組み込みの作戦に戻す（台本の待機中の部隊は戻さない）。
- 座標の移し方（keep・arrive）や、新しい地図で改めて出した移動の扱いは変えていない。保存形式も変えていない。

## 試験（Linux、Godot 4.7.2 headless）
- check_issue_2722_switch_arrive 8/0（修正前は 5/3。組み込みの作戦に戻ることも確かめる）
- check_battle_ai_script 76/0、check_durable_map_switch 37/0、check_battle_checkpoint 26/0、check_issue_2770_switch_classic 18/0、
  check_battle_event_entry 74/0、check_gimmick_person_march 83/0

## レビュー後の追加
- 台本の説明 BATTLE-AI-SCRIPT.md の入口の表に、切替で取り消された移動は on_arrive・on_move_timeout を呼ばないことを追記した。
- レビューの指摘で、人の操作に変わった軍の部隊は戻さない（_check_moves と同じ決まり）ようにした。
