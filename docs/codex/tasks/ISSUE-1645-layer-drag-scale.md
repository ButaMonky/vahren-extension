# #1645 レイヤー編集パネルのCtrl＋右ドラッグ
#1563 第1段階、ff3e30c2。AviUtl2 2.1.21a説明書「レイヤー編集」とstyle.confの高さ24/32/48、既存実測の28段階倍率を参照。編集エリアで左右に拡縮、レイヤー名で上下に行高を変更。通常右ドラッグとクリックの処理を含めて独立化。目盛り・描画・ヒット判定・縦スクロールを同期。作品や履歴には記録しない。2解像度と関連試験・独立レビュー。感度や増減方向は実機照合待ち。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_scrollbar.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_view_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_drag_scale.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-drag-scale.md
allow: docs/codex/reports/images/issue-1645-layer-drag-scale.png
```
