# #1645 レイヤーのフィルタ効果帯
第1段階 #1563。eebdb476 から codex/1645-effect-bands。実機メニュー調査.csv と実寸比較1642/フィルタ効果確認2278 を根拠に空白の「フィルタ効果を追加」99項目を有効にし、独立した帯と設定UIを追加。フィルタオブジェクトとは別種で、同名の保存値を共有。フィルタ処理やスクリプト実行は含まない。大小2解像度、既存メニュー・フィルタ帯、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_fields.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_objects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_options.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_effect_bands.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_blank_menu.gd
allow: docs/codex/reports/images/issue-1645-effect-bands*.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-effect-bands.md
```
