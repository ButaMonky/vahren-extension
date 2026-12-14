# #1645 レイヤー編集の文字
第1段階。bb159661。実機2.1.21aの帯名・段名の書体と濃さを比較。編集画面の該当箇所に限定し、字幕や他のUIの設定は保つ。短い帯での欠け方、UI書体、ホバーを検証。実画面、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_ui_font.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_type.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-layer-type.md
allow: docs/codex/reports/images/issue-1645-layer-type.png
```
