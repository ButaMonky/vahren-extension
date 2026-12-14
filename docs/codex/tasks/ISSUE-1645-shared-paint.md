# #1645 隣接境界とShift移動
第1段階。71233b66。2.1.21aで実測した隣接時とShift操作時の選択色・端の表示、隣接連動ON時のShift移動で隣の帯が伸縮する操作を反映。OFF・単体・グループ・取消・固定帯・中間点を確認。実画面、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_edge_motion.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_shared_paint.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-shared-paint.md
allow: docs/codex/reports/images/issue-1645-shared-paint.png
allow: docs/codex/reports/images/issue-1645-shared-shift.png
```
