# #1645 分割片をShiftで端から移動
第1段階 wave1226 5514e4fc。別段の分割片をShiftで動かすと表示のみで確定できない差を修正。クリッピングの共通土台の案内は重なりを防ぎ、通常の片は #2200 の分離を共用する。隣接伸縮・グループ・履歴・長さの維持を確認。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_edge_motion.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_split_shift.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-split-shift.md
allow: docs/codex/reports/images/issue-1645-split-shift.png
```
移動後のコマ丸めを終えた区間で重なりを判定。共通関数の既定動作は維持。
