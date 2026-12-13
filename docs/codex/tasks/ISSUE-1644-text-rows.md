# #1644 テキストの通常表示を内部設定から分離
#1563 第1段階、ee7342a3。実機の標準文字にない太さ等を通常の表示から除き、既存の入力・値を保持。色と速度の見出しを合わせる。ほかの種類は混在箇所を調査して記録。2解像度、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/tests/editor_issue_1642_number_rows.gd
allow: prototypes/09_strategy/tests/editor_issue_1644_text_rows.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1644-text-rows.md
allow: docs/codex/reports/images/issue-1644-text-rows.png
```
