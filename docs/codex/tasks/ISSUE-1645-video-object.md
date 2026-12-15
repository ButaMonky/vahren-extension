# #1645 右クリックから動画ファイルを追加
第1段階 wave1226 ce4f2db1。空白のメディア追加で押した段・時刻に動画ファイルの帯を作る。設定欄のファイル選択から既存の非同期取り込みで同じ帯に割り当て、取り消せるようにする。実機348の既定値、再生位置・速度・ループ・音声付きの操作と描画を確認。通常ドロップは維持。既存素材処理を再利用し、新規デコーダーは作らない。独立レビュー・関連試験。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_object.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_video_object.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-video-object.md
allow: docs/codex/reports/images/issue-1645-video-object.png
```
