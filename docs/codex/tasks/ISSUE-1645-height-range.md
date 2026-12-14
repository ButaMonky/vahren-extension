# #1645 縦幅変更と再配置の同期
70fa56e1 の対象に Timeline.refresh_height を追加。全段の物理高さと段単位のスクロールを両立し、行高変更後の先頭を維持する。既存拡縮試験、先頭位置、端送り、表示段、縦バー、独立レビューを含める。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_view_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_height_anchor.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-height-anchor.md
allow: docs/codex/reports/images/issue-1645-height-anchor.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
```
