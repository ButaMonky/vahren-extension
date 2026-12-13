# #1645 空き段の鍵と表示
#1563 第1段階。d6955294。実機2.1.21aで空のLayer2に鍵と非表示を設定し複製すると両段にlock=1とhide=1。編集メニュー・見出し・段設定に反映し、複製と段番号変更、履歴を確認。非表示は下見。2解像度、独立レビュー、範囲検査。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layers.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_cursor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_empty_flags.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-empty-flags.md
allow: docs/codex/reports/images/issue-1645-empty-flags.png
```
