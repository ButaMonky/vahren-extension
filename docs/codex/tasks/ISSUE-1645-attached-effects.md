# #1645 既存帯のフィルタ効果
第1段階 #1563。eaeccb6a から codex/1645-attached-effects。実機メニュー調査、実寸比較1642/フィルタ効果確認2278/screen の stack、stack_bottom、stack_effects に基づき帯右クリック・設定＋・設定右クリックの効果追加を接続。対象別の候補、複数・重複追加、設定行、折りたたみと履歴、ロックを確認。描画・音声処理・スクリプト実行は対象外。Dot #2235 の section は変更しない。大小2解像度、関連回帰、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_options.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_attached_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_attached_effect_rows.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_attached_effects.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_effect_menus.gd
allow: docs/codex/reports/images/issue-1645-attached-effects*.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-attached-effects.md
```
