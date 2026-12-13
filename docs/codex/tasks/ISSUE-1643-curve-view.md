# #1643 #1642 時間制御編集の表示と拡大操作
#1563 第1段階、9165cfd5。AviUtl2 2.1.21a同梱説明書275～295行、実機の時間制御編集.json、提供された曲線画像を参照。カットシーンの専用パネルだけ横を値・縦を時間にし、制御ハンドルの描画と入力を対応。12段階拡大、横方向のみ、Ctrlホイール、右ドラッグと右クリックを分離。既存の補間式とデータは維持。中間点・制御点の追加、プリセット等は別。2解像度、関連試験、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_detail_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_time_control.gd
allow: prototypes/09_strategy/scripts/editor/motion_ease_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1643_curve_view.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1643-curve-view.md
allow: docs/codex/reports/images/issue-1643-curve-view.png
```
