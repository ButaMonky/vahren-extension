# #1645 カメラ制御帯を選んだ時のメニューと設定欄

第1段階。c51d1557。実機保存例と提供資料のカメラ制御・効果分類を照合。帯と設定欄でカメラ制御の光源等5種、カメラ効果3種を表示。カメラ制御に標準描画を付けず、焦点レイヤーを含む12項目を順に表示し、数値・折りたたみ・編集履歴を確認する。焦点レイヤーの描画処理や各効果の適用は後続段階。関連試験、大小の実描画、独立レビュー、CI。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_camera_control.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_camera_panel.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-camera-panel.md
allow: docs/codex/reports/images/issue-1645-camera-panel.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1563_camera_control.gd
```
