# #1647 標準タイトルバーのない5枚
第1段階 #1563 起点57b9ad74。#1948 実測の5枚だけ標準タイトルバーを外す。144dpi時は外枠10px、従来の色設定の内寸296×533と最大化・復元を維持。辺と角のサイズ変更、見出しの移動、ボタンと右クリックの共存を確認。実機で未確定の部分は記録。2解像度、独立レビュー、範囲、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_window_frame.gd
allow: prototypes/09_strategy/tests/editor_issue_1647_window_zoom.gd
allow: prototypes/09_strategy/tests/editor_issue_1647_window_frame.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1647-window-frame.md
allow: docs/codex/reports/images/issue-1647-window-frame.png
```
