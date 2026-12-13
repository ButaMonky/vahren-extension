# #1645 帯の単クリックと段の選択
#1563 第1段階 03c1a9ce。実機比較11。単クリック時のフォーカスと段選択を4条件で確認。既定のクリックで再生位置を維持し明示した吸着は維持。鍵付きの帯と中間点には帯用メニューを出し編集は許可しない。2解像度、独立レビュー、関連試験、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_right_cursor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_click_focus.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-click-focus.md
allow: docs/codex/reports/images/issue-1645-click-focus.png
```
