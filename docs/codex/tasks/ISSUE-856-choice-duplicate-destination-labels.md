# ISSUE-856 同名の選択肢の行き先を見分ける

対象: 選択肢の［選んだ先］に同じ種類・題名の別IDが並ぶ場合だけ、表示名の先頭に場面IDを添える。重複がない表示、別の種類の同じ題名、他の行き先、章・参照ピッカー、選択先ID、選択肢本文、Lua値と実プレイヤーの遷移は不変。短幅ウィンドウでIDが見えることを実画面で判定する。配備・旧セーブは対象外。

管理記録 #856 comment-7881644912 / #228 の同日・同枝の正式範囲。起点 c1763afd7d1c1fa9cc1f7a177ed5d2e47c085c92、枝 codex/856-choice-duplicate-destination-labels。

```scope
allow: docs/codex/tasks/ISSUE-856-choice-duplicate-destination-labels.md
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_choice_duplicate_destination_labels.gd
```
