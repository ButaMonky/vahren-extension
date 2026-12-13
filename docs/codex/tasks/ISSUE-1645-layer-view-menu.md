# #1645 #1641 レイヤー編集の範囲と行高のメニュー
#1563 第1段階、f0e36ab1。2.1.21a実機採取済みの編集→フレーム範囲選択、編集→移動、表示→レイヤー編集の拡大表示。選択端を設定・移動・解除、行高変更、端での無効化。Shift選択・Ctrl右ドラッグと同じ状態を使用。既存操作列の有無による実描画比較は検討用。2解像度・独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_frame_range.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_view_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_view_menu.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-view-menu.md
allow: docs/codex/reports/images/issue-1645-layer-view-menu.png
```
