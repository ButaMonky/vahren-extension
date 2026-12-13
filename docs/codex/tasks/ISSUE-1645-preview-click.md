# #1645 プレビュー再生中のクリック
#1563 第1段階、起点b8825846。実機2.1.21aの再生開始位置からの停止復帰と一時停止を区別し、レイヤー編集のオプションと再生バー、メニューを接続。待機中の続行を維持し、再生を止めるクリックで帯を変更しない。2解像度、独立レビュー、範囲検査、CI。
既存の補助操作バー試験では、現行UIに合わせてその他メニューから表示してから操作する。
```scope
allow: prototypes/09_strategy/tests/editor_cutscene_toolbar.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_row.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1640_preview_row.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_preview_click.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-preview-click.md
allow: docs/codex/reports/images/issue-1645-preview-click.png
```
