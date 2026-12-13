# #1645 #1563 ドロップした静止画の長さ

第1段階 db785a6e。2.1.21aの時間軸上での配置規則を確認し、静止画の初期尺と同段での衝突処理を反映。混在・PSD・時刻指定なしを区別し、倍率別の実描画、隙間、Undo、既存の読み込みを確認。独立レビュー・範囲・CI。提供資料はリポジトリに含めない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_position.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_media_position.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-still-drop-span.md
allow: docs/codex/reports/images/issue-1645-still-drop-span.png
```
