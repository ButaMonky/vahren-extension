# #1637 テキスト編集・時間制御編集・色設定
Codex wave1226/vahren-extension、#1563 工程1C。実機2.1.21aの見出し、表示メニューと配置を基準に、選択した帯の本文・使用中の曲線・色を別パネルから編集する。既存の入力に接続し、対象を切り替えても旧選択に書き戻さないことを隔離画面で確認する。再生処理と保存仕様は変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_detail_panel.gd
allow: prototypes/09_strategy/tests/editor_issue_1637_detail_panels.gd
allow: docs/codex/reports/images/issue-1637-detail-panels.png
allow: docs/codex/reports/2026-12-13_ISSUE-1637-detail-panels.md
```
