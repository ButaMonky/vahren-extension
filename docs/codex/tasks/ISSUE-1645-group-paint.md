# #1645 グループの移動と端の描画
第1段階。5a8ed3c5。2.1.21aで実測したグループの押下・段移動・同じ側の端を伸縮する表示。操作する端だけ強調、選択中の2帯を移動先に描く。1623_group_trimの旧枠色を実測選択色で検査し、連動の範囲の検査は維持。単体・Ctrl・共有境界との区別、実描画、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1623_group_trim.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_group_paint.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-group-paint.md
allow: docs/codex/reports/images/issue-1645-group-paint.png
allow: docs/codex/reports/images/issue-1645-group-handle.png
```
