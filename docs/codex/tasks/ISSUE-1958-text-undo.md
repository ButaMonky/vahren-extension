# #1958 本文の操作履歴を対象ごとに分離
#1637 #1563 第1段階 81f1b149。本文編集のローカル履歴を別帯・親子で混ぜない。同じ帯での再選択、窓移動、設定との連動、作品の履歴も確認。独立レビュー・範囲・CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_detail_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1958_text_undo.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1958-text-undo.md
```
