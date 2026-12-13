# #1645 設定欄が空のときのCtrl選択
#1563 第1段階。513163cc起点。AviUtl2 2.1.21aで未選択からのCtrl操作、編集メニューの有効状態と対象を測定。設定対象を選ばずに範囲選択し、コピー・削除・長さ・グループ、表示切替・アンカー・見出しの操作を行えるようにする。解除後の削除防止、実画面、関連試験、独立レビュー、範囲検査とCIを確認。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_length_dialog.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_unfocused_selection.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-unfocused-selection.md
allow: docs/codex/reports/images/issue-1645-unfocused-selection.png
```
