# #1645 #1638 #1563 素材を落とした段と時刻

第1段階 de976b95。素材一覧からのD&Dで座標を捨てていた操作を修正。通常・別窓で空き段の時刻と段を取り、既存の複数帯移動に従い衝突を回避。読み込みの前後で位置を保持。OS入力も同じ経路で扱い、時間軸以外では従来の配置を維持。関連試験、実描画、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_position.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_media_position.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-media-position.md
allow: docs/codex/reports/images/issue-1645-media-position.png
```
