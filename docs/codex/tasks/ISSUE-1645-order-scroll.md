# #1645 段名の並べ替え中に移動先を固定
#1563 第1段階。起点1f355e4a。仮並べ替えで使用最下段が上がっても押下時の段数を確保し、同じ画面位置で離した段が移動先になること。Escで位置と内容を維持。確定後は通常の表示段数と最下段＋3。既存の表示段数仕様を維持。内部処理や描画意匠は変更しない。2解像度の入力試験、関連試験、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_order_scroll.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-order-scroll.md
```
