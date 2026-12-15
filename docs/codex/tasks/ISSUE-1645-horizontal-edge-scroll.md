# #1645 帯本体ドラッグの左右端送り
第1段階 wave1226 81a2405c。AviUtl2 2.1.21a の実測に合わせ、帯本体が時間領域の左右端を越えたとき、移動入力ごとに表示開始を送る。確定時は最後に見えたガイドを維持。静止・端調整・上下送り・取消と履歴を確認。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_edge_scroll.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_horizontal_edge_scroll.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-horizontal-edge-scroll.md
allow: docs/codex/reports/images/issue-1645-horizontal-edge-scroll.png
```
