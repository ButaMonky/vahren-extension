# #1645 効果エイリアスの追加メニュー設定
第1段階 #1563。0edfcca7からcodex/1645-alias-order。実寸比較1642/効果別名2304/settingscheck.txt・label.txtと実機説明書322–329行を基に、追加メニュー設定一覧に効果別名を反映し、移動・階層・非表示・復帰、同名の帯との分離、既存帯への追加を検査。空白の帯メニューに効果別名を混ぜない。Dotの担当部分や描画処理は対象外。独立レビューと関連試験を実施。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_menu_order.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_curve_menu_settings.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_alias.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_alias_order.gd
allow: docs/codex/reports/images/issue-1645-alias-order.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-alias-order.md
```
