# #1646 プレビュー編集のXY軸グリッド
第1段階 #1563 起点8ad34b2d。[実機メニュー・設定調査](https://github.com/ButaMonky/vahren-extension/issues/1646#issuecomment-7678548718)。表示と右クリックを共有し、オプションから横幅・縦幅・任意X軸・任意Y軸を変更。等間隔線は中央から、任意線は正負に応じて両端から。表示は編集用、設定はカットごと。倍率・移動・別窓・余白・取消・履歴と2解像度を検査。カメラ制御の格子は別。独立レビュー、範囲、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_stage.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_context.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_xy_grid.gd
allow: prototypes/09_strategy/tests/editor_issue_1646_xy_grid.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1646-xy-grid.md
allow: docs/codex/reports/images/issue-1646-xy-grid.png
```
