# #1950 複数選択中の施錠と編集コマンド
#1645 #1563 第1段階 eaa92b97。施錠後に残る帯の選択とコマンドの整合。設定欄への勝手な移動、保護された組の部分編集を防ぐ。履歴往復と実削除を確認。独立レビュー、範囲、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1950_lock_selection.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1950-lock-selection.md
```
