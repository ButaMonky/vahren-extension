# #1645 レイヤー編集の縦送り
第1段階。6c3f7f42。実機と同様、最下部・右ドラッグ・選択行表示で先頭行を見切れさせず、段を増やす操作と最終段の表示を保つ。行高別の実測・描画確認、関連試験、独立レビューを行う。作品の仕様は変えない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_row_origin.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-row-origin.md
allow: docs/codex/reports/images/issue-1645-row-origin.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_scrollbar.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_edge_scroll.gd
```
