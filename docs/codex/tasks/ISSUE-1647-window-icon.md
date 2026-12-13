# #1647 独自見出しの左端メニュー
第1段階 #1563 起点d3955444。実機2.1.21aの5枚で、左端のアイコンを押して統合・復元・移動・サイズ変更・最小化・最大化・閉じるを操作。既存の対象選択を見出し側に残す。窓とタブへの影響、最大化復元を2解像度で確認。独立レビュー・範囲・CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_window_frame.gd
allow: prototypes/09_strategy/tests/editor_issue_1647_window_zoom.gd
allow: prototypes/09_strategy/tests/editor_issue_1647_window_frame.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1647-window-icon.md
allow: docs/codex/reports/images/issue-1647-window-icon.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_window_menu.gd
```
