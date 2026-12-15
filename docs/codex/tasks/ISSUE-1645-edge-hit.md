# #1645 通常ドラッグで長さ変更と移動を切り替える位置
第1段階 wave1226 起点629d352a。AviUtl2 2.1.21a実測342以降で通常の左右端を調査。短い帯も本体の移動と長さ変更を実測に合わせ、ポインターと実操作の対象を一致させる。Ctrl＋Shift範囲選択と密着帯の既存操作を維持。必要な関連試験と独立レビューを実施。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_edge_hit.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-edge-hit.md
```
