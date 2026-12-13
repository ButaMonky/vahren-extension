# #1638 #1563 シーン再生の操作

第1段階、b97e5585。2.1.21aのシーン再生画面・操作部メニュー記録に従い、倍率と時刻指定をシーン再生側で操作できるようにする。別窓と通常表示、連動、実描画、独立レビュー、範囲検査とCI。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_player_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_seek_dialog.gd
allow: prototypes/09_strategy/tests/editor_issue_1638_player_controls.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1638-player-controls.md
allow: docs/codex/reports/images/issue-1638-player-controls.png
```
