# ISSUE-2178 A5 明示除外した兵を開幕の話者にしない

開幕時に従来の抽選が明示的な対象外（original_opening_eligible が厳密なfalse）を引いたときにだけ選び直し、戦況の発話は従来の乱数状態から続行する。資格あり・無印・無効な型の選択、戦況の通知・PCM・履歴、A1/A4、勝敗、画面時計、既存配備と旧セーブは対象外。

```scope
allow: prototypes/09_strategy/scripts/battle_talk.gd
allow: prototypes/09_strategy/tests/check_issue_2178_opening_keeps_talk_rng.gd
allow: docs/codex/tasks/ISSUE-2178-a5-opening-eligibility.md
allow: docs/codex/reports/2026-12-20_ISSUE-2178-a5-opening-eligibility.md
```
