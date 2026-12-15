# #1645 既存帯への効果追加キー
第1段階 #1563。d07a96f1 から codex/1645-effect-key。実寸比較1642/効果追加キー2294 の add と unselected、実機メニュー87項目.csv を根拠に、E とその再割当、操作元ウィンドウのポインター位置、選択中の既存帯への末尾追加を確認する。未選択・ロック・入力中の扱い、上部メニュー、関連回帰、独立レビューを含む。パネル配置や描画処理は変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_shortcuts.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_effect_key.gd
allow: docs/codex/reports/images/issue-1645-effect-key.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-effect-key.md
```
