# #1647 全18パネルの表示と分離
第1段階 #1563 起点 e43cb576。実機記録 #1626 にある配置操作を、全18枚の表示メニュー、分離、別窓を閉じて再表示、統合で追う。2解像度、実画面。表示や寸法・所属が崩れる箇所を直す。独立レビュー、範囲検査、CI。複数DPIとレイアウト保存は別作業。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1647_window_roundtrip.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1647-window-roundtrip.md
allow: docs/codex/reports/images/issue-1647-window-roundtrip.png
```
