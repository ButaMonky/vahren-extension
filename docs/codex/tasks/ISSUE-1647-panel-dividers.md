# #1647 別エリアを開閉したときの境界
第1段階 #1563 起点faed60fc。調整済みの境界は、別のエリアの中身だけが変わっても初期値に戻さない。分割構成が変わった部分は従来の初期配分と最小幅に従う。レイアウトのファイル保存やモデル読込は対象外。2解像度の実画面で確認、独立レビュー、範囲検査とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1642_panel_separator.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1647-panel-dividers.md
allow: docs/codex/reports/images/issue-1647-panel-dividers.png
```
