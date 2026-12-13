# #1647 メディアエクスプローラーのパスとタブ
#1563 第1段階 起点143e0897。AviUtl2 2.1.21a実機で表示メニューの4つのパスと分離時の「メディアエクスプローラー:1」「メディアエクスプローラー:2」を確認。タブのパス連動は同梱履歴に基づく。タブの短縮表示は実機の詳細未確認。既存のプロジェクト初期位置とuser://の省略を維持。移動・履歴・同名・表示切替・別窓・2解像度、関連試験と独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_explorer_panel.gd
allow: prototypes/09_strategy/tests/editor_issue_1647_media_tabs.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1647-media-tabs.md
allow: docs/codex/reports/images/issue-1647-media-tabs.png
```
