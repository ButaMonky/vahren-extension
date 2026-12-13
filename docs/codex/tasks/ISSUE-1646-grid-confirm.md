# #1646 XYグリッドの同値確定
第1段階 #1563 起点4bbe5491。[Dot報告](https://github.com/ButaMonky/vahren-extension/issues/1646#issuecomment-7678982573)。JSON読込後もグリッド設定を変えずに確定した場合は、作品・履歴・未保存表示を維持。実変更は1件、取消で元の状態。既存専用試験に追加、独立レビュー、範囲、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_xy_grid.gd
allow: prototypes/09_strategy/tests/editor_issue_1646_xy_grid.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1646-grid-confirm.md
```
