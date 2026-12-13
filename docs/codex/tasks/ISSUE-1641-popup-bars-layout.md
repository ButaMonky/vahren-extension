# #1641 #1645 メニューと操作バーA案の配置検査
#1563 第1段階。dbf207c9、先行仕様 a1df5fe9、e181a771 を含む。実機の表示メニューと描画を比較し、作者選択A案で上下の操作バーを普段は隠しその他から表示する。指定時間入力も維持。既存 #1595 の試験は非表示の行の寸法を検査して4件失敗したため、初期非表示を確認後に両方を表示する。従来の表示時の全ボタン収容判定を維持。2解像度での描画、関連試験、レビュー、範囲検査。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_popup_style.gd
allow: prototypes/09_strategy/tests/editor_issue_1641_popup_style.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1641-popup-style.md
allow: docs/codex/reports/images/issue-1641-popup-style.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_ruler_menu.gd
allow: prototypes/09_strategy/tests/check_issue_1595_cutscene_layout.gd
```
