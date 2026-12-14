# #1645 レイヤー編集の縦幅変更
第1段階。e96c1589。実機の表示メニューで32→48→32→24→32の各変更で先頭行を維持。開発版で連続操作を含め調査・修正し、表示範囲の端以外で同じ先頭行を維持すること。実画面確認、関連試験、独立レビュー。既定の空き段数は変えない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_view_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_height_anchor.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-height-anchor.md
allow: docs/codex/reports/images/issue-1645-height-anchor.png
```
