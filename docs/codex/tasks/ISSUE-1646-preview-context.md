# #1646 プレビュー面の右クリック
#1563 鍵付き帯は #1645 726bce20 の帯メニュー内で配置有効・削除無効を確認。第1段階 起点4c155764。AviUtl2 2.1.21aのプレビュー背景と円の右クリック実機記録を基準に14項目と下位項目を再現。拡大表示・ウィンドウ配置・音量計・回転アンカー・中心点・スナップを接続し、未実装項目は無効と明記。通常と別窓、2解像度、関連試験と独立レビュー、範囲とCIを確認。
```scope
allow: prototypes/09_strategy/tests/editor_issue_1626_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_lens.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_guide.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_context.gd
allow: prototypes/09_strategy/tests/editor_issue_1646_preview_context.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1646-preview-context.md
allow: docs/codex/reports/images/issue-1646-preview-context.png
```
