# #1647 別窓の最大化と復元
第1段階 #1563 起点 c0480e5c。実機2.1.21aで色設定の通常矩形と最大化状態を別々に保持することを確認。開発版の別窓の開閉と統合後の再分離でこの区別を維持する。通常時は移動だけでも追従。ファイル保存は別作業。実画面・2解像度・独立レビュー・範囲検査・CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1647_window_zoom.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1647-window-zoom.md
allow: docs/codex/reports/images/issue-1647-window-zoom.png
```
