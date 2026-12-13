# #1641 カットシーンの上部メニュー
Codex wave1226/vahren-extension、#1563 工程1並行。実機2.1.21aのメニュー構造をWin32から取得。5組の順序と階層、区切りを反映し、既存の選択・編集・表示切替・再生と接続。個人の履歴・登録レイアウトやパスは取り込まない。未接続項目は無効表示。素材を末尾固定位置から項目名で探すよう試験側を追従させる。隔離無音でメニューと連動を確認。C++や動画出力機能の実装はしない。
```scope
allow: prototypes/09_strategy/tests/editor_issue_1638_explorer_player.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.json
allow: prototypes/09_strategy/tests/editor_issue_1641_main_menu.gd
allow: docs/codex/reports/images/issue-1641-main-menu.png
allow: docs/codex/reports/2026-12-13_ISSUE-1641-main-menu.md
```
