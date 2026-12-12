# #1606 戦闘の選択結果で次の会話を変える
Codex 94dacb12。#1563 項目5。出撃待ちの物語と戦闘直後の自動イベントへ選択結果を引き継ぎ、決定前後の実セーブ枠と分岐を検証。戦闘計算や戦略ルールは対象外。
```scope
allow: prototypes/09_strategy/scripts/strategy/strategy_main.gd
allow: prototypes/09_strategy/tests/check_issue_1606_story_choice.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1606-story-choice.md
```
