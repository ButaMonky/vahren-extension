# #1604 戦闘中のカットシーンで選択し結果を返す
Codex 8d8eee45。#1563 項目5。戦略と同じ帯を使用し、選択中は停止、決定後は目印と選択結果を反映し、終了時に一度だけ呼出元に返す。保存・復元を含む。戦闘計算やマップ編集は対象外。
```scope
allow: prototypes/09_strategy/scripts/gimmick_view.gd
allow: prototypes/09_strategy/scripts/main.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_choice_play.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/tests/check_issue_1604_battle_choice.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1604-battle-choice.md
```
