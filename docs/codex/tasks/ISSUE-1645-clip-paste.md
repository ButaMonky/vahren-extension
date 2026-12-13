# #1645 クリッピングをまとめて貼る段
#1563 第1段階。7e29efde。実測したLayer3・4への貼り付けを再現。土台と子を保ち、指定位置の描画順が成立する場合はカーソル段を優先する。既存の列を壊す場合は従来の配置を維持。2解像度、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_clip_paste.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-clip-paste.md
allow: docs/codex/reports/images/issue-1645-clip-paste.png
```
