# #1642 レイヤー編集の文字の鮮明さ
#1563 第1段階。fa88016d。実機の文字寸法を維持する単独起動を用意。1280×720以上はゲーム用の端数縮小を避け、狭い場合は操作域を残す。下見の字幕は背景・画像と分けて補間。ゲーム画面の倍率と描画は維持。体験用の帯は終了時に破棄。複数解像度の実描画と独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor_window.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/tests/editor_issue_1642_editor_pixels.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1642-editor-pixels.md
allow: docs/codex/reports/images/issue-1642-editor-pixels.png
```
