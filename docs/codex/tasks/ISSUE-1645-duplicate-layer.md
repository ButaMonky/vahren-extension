# #1645 現在のレイヤーを複製

#1563 第1段階。25febc03。AviUtl2 2.1.21aで実測。編集のレイヤー操作から現在段の全帯を直下に複製し、後続段と段名を移し、時刻・元の選択を維持。鍵と名前も複製。複写のID再割り当てを共用し、一括取消。2解像度で描画、独立レビュー、範囲検査。

既存のレイヤー操作試験で、未接続としていた複製の有効状態を反映。

```scope
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_actions.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_duplicate_layer.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-duplicate-layer.md
allow: docs/codex/reports/images/issue-1645-duplicate-layer.png
```
