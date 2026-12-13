# #1645 Ctrl右ドラッグの連続拡縮
#1563 第1段階、711efa22。AviUtl2 2.1.21a 実測に基づき、時間軸左端・目盛り下端から押した距離と現在の距離の比で変更、先頭位置を維持。表示倍率0.002～20px/コマ、行高24～48px。メニューは段階式。固定16px刻み仮説の試験を実測値に変更し2解像度で入力確認、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_view_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_drag_scale.gd
allow: docs/codex/reports/images/issue-1645-continuous-scale.png
allow: docs/codex/reports/2026-12-13_ISSUE-1645-continuous-scale.md
```
