# #1645 時間方向の右ドラッグ
#1563 第1段階、19528e4c。AviUtl2 2.1.21a で実測。移動量を倍率で割りフレーム単位に切り捨て、押下時点を基準に横送りする。縦送りは併用可。Ctrl拡縮、右クリック、再生位置と履歴を維持。2解像度で入力、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_view_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_pan.gd
allow: docs/codex/reports/images/issue-1645-layer-pan.png
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-pan.md
```
