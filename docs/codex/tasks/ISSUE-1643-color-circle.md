# #1643 #1642 色相環の向きと基準角度
#1563 第1段階、3fc3251a。AviUtl2 2.1.21a の色設定見出し右クリック記録、提供された実機画像の色相環12方向、設定値ColorCircleAngle=60を照合。上から時計回りに色相を増加させ、見出しのオプションから基準角度を変更。色相環の表示・選択を一致させ、作品の色と履歴には影響させない。角度入力画面の細部は実機未確認。2解像度で描画・操作を試験。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_detail_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_color_picker.gd
allow: prototypes/09_strategy/tests/editor_issue_1643_color_picker.gd
allow: docs/codex/reports/images/issue-1643-color-circle.png
allow: docs/codex/reports/2026-12-13_ISSUE-1643-color-circle.md
```
