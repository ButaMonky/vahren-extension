# #1645 下端の仮行追加後にスクロール位置を反映
#1563 第1段階。7a306a3f。帯を最下段に運んだときの既存仕様（ISSUE-1645-layer-edge-scroll）を維持。スクロール範囲が広がる前に送りが消える問題を調べ、再配置完了後に1行だけ送る。隔離描画・原本試験で確認し、確定・取消・静止時の既存期待値は変えない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_edge_scroll.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-edge-resize.md
```
