# #1642 #1643 設定数値行の寸法と時計
#1563 第1段階。実機2.1.21aで幅316pxのオブジェクト設定を計測し、左右6px、項目96px、間6px、固定数値の横棒160px、行ピッチ24pxに合わせる。時計は項目の内側。既存のキー追加、詳細表示、数値変更、履歴は維持。レイヤー設定の横棒は変更しない。2解像度の描画と入力、既存の設定試験で確認する。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_track_bar.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_number_caption.gd
allow: prototypes/09_strategy/tests/editor_issue_1642_number_rows.gd
allow: docs/codex/reports/images/issue-1642-number-rows.png
allow: docs/codex/reports/2026-12-13_ISSUE-1642-number-rows.md
```
