# #1645 Ctrl＋Shiftで左右端から範囲移動
第1段階 wave1226 cf28f1a4。実機333・334の左右端×選択3種に合わせる。帯の長さ、選択、設定と時刻を維持し、通常端操作とキー範囲選択に影響しないこと。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_range_drag.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-range-edges.md
```
