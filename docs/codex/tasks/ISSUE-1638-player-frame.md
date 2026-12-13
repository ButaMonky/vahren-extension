# #1638 #1563 シーン再生の見出し・映像・レベル表示

第1段階 58bb59af。AviUtl2 2.1.21a 40411.pngと同寸で比較。時刻操作列を除く見出し、閉じる、映像背景、左右メーターと個別表示切替。既存の編集用描画と音量測定を利用。通常・別窓、関連試験、独立レビュー、範囲、CI。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_player_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_player_header.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_status_meter.gd
allow: prototypes/09_strategy/tests/editor_issue_1638_player_frame.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1638-player-frame.md
allow: docs/codex/reports/images/issue-1638-player-frame.png
```
