# #1645 単体の移動・伸縮プレビュー
57421fb2。第1段階。2.1.21aで実測した単体の押下・横移動・別段移動・左右の端の表示を再現。時刻表示オプション、連動操作、確定処理を維持。実描画・入力、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_single_paint.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-single-paint.md
allow: docs/codex/reports/images/issue-1645-single-paint.png
allow: docs/codex/reports/images/issue-1645-single-edge.png
```
