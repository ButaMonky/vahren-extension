# #1645 最後の帯の右端に沿うガイド
第1段階。起点56f58a97。2.1.21a実画面で測った1pxの末尾線を、段の先頭・罫線・選択段を分けて描く。ドラッグ中も追従。従来の境界で暗転する試験は線の直後の暗転と線自体を検査。試験、実画面、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_last_band.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_drag_paint.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-end-guide.md
allow: docs/codex/reports/images/issue-1645-end-guide.png
```
