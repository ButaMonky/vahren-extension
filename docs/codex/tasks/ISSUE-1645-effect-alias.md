# #1645 効果見出しのエイリアス
第1段階 #1563。453d33fc から codex/1645-effect-alias。実寸比較1642/効果別名2304 の register2, choices, reuse に基づき、既存帯の効果を右クリックして登録し、追加メニューのラベル階層から設定を再利用する。開発版の保存先に分離し実機のデータとは混ぜない。専用試験、関連回帰、独立レビュー、画面比較。描画やスクリプト実行、Dot #2235のsectionは対象外。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_alias.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_alias_dialog.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_alias.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_attached_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_context.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_effect_alias.gd
allow: docs/codex/reports/images/issue-1645-effect-alias.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-effect-alias.md
```
