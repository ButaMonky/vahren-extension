# #1645 レイヤー編集で帯を下端へ運んだときのスクロールと拡張
#1563 第1段階、686b9ec0。AviUtl2 2.1.21a実測。帯本体を上下端に運ぶと移動入力で1行送る。下端で動かし続けて最終段を越えられるよう仮の空行を追加。静止中の自動連続移動はしない。最後に示した位置と確定位置を一致させ、Escで作品と仮行を戻す。初期100段・上限・保存形式は変更しない。2解像度・独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_edge_scroll.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_edge_scroll.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-edge-scroll.md
allow: docs/codex/reports/images/issue-1645-layer-edge-scroll.png
```
