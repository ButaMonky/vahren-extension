# ISSUE-801 開始時刻の名前と空の台本の初期目盛り

- 担当 Codex。起点 `19c1e52f`、枝 `codex/801-gimmick-start-display`。親 #801・#1160、先行 #1416・#1457。
- 開始時刻欄で「戦闘開始から」と「条件成立から」を表示する。条件の適用・解除・台本切替・再読込に追従する。既存の値と操作は維持する。
- 時間が設定されていない台本は、最初と「全体を表示」で0秒から約30秒を秒目盛りで表示する。始点以外に時刻がある短い台本の全体表示と手動拡大は従来どおり。

```scope
allow: prototypes/09_strategy/scripts/editor/gimmick_event_list.gd
allow: prototypes/09_strategy/scripts/editor/timeline_view.gd
allow: prototypes/09_strategy/tests/check_issue_801_start_display.gd
allow: prototypes/09_strategy/tests/check_issue_801_start_display.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-801-start-display.md
```
