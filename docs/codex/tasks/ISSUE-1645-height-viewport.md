# #1645 縦幅変更と表示領域
70fa56e1、75faa9f2の照合結果により全高の条件を訂正。#2007で先頭を行単位とし最下部に空き最終段の一部を表示したため、旧拡縮試験の全段ぶんの高さと縦バー試験の末尾一致は同時に成立しない。前者を100段の維持、38pxの整数行で送れる正確な全高、末尾に到達した時の先頭位置と最終段の判定に更新。縦バー試験と本線の高さ計算は維持。行高変更時は再配置後に先頭を引継ぐ。2解像度、独立レビュー、実測と実画面。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_view_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_height_anchor.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-height-anchor.md
allow: docs/codex/reports/images/issue-1645-height-anchor.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_drag_scale.gd
```
