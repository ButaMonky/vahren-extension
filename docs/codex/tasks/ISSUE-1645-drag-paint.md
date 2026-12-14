# #1645 Ctrl選択と移動中の帯
79f9c167。第1段階。AviUtl2 2.1.21a実画面に合わせCtrl選択の塗りと設定対象の破線を分け、複数ドラッグ中は移動先に帯を描く。画面外時刻表示は維持。既存の破線形状比較は設定対象で継続し、移動中の旧黄色枠の画素期待を実測色に変更。描画・入力・取消・実画面、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_control_ranges.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_drag_paint.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-drag-paint.md
allow: docs/codex/reports/images/issue-1645-drag-paint.png
allow: prototypes/09_strategy/tests/editor_issue_1645_band_outline.gd
allow: prototypes/09_strategy/tests/editor_issue_1158_group_drag.gd
```
