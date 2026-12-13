# #1645 Ctrl複数選択と設定対象
#1563 第1段階。6355e05a起点。AviUtl2 2.1.21aで通常クリック後のfocusと削除対象を比較。通常の設定対象とCtrlで明示した帯を区別し、矩形・段名・ダブルクリックで追加、Ctrlクリックで個別切替、Ctrl+Shiftで選択範囲を拡張。長さ変更、選択解除、コピー、削除、組、通常クリックでの戻りを確認する。試験の旧想定は実機記録に合わせて改め、独立レビュー・範囲検査・CIを行う。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_length_dialog.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_ctrl_selection.gd
allow: prototypes/09_strategy/tests/editor_issue_1619_band_selection.gd
allow: prototypes/09_strategy/tests/editor_issue_1614_band_clipboard.gd
allow: prototypes/09_strategy/tests/editor_issue_1621_band_groups.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_group_click.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-ctrl-selection.md
allow: docs/codex/reports/images/issue-1645-ctrl-selection.png
```
