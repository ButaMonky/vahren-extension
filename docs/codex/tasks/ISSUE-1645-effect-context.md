# #1645 既存帯の効果見出しメニュー
第1段階 #1563。9f7c5576 から codex/1645-effect-context。実寸比較1642/効果追加キー2294/header.txt、効果見出し2301/reset.txt、説明書206–208行を基に効果見出しの右クリックの項目・区切りと表示寸法、選んだ効果の初期化・初期値保存と標準復帰を確認。設定は開発版専用に分離。描画処理、スクリプト実行、メディア入出力の初期値、Dot #2235のsectionは対象外。専用試験・関連回帰・独立レビューを行う。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_attached_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_context.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_effect_context.gd
allow: docs/codex/reports/images/issue-1645-effect-context.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-effect-context.md
```
