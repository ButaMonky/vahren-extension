# #1645 既存帯のある段にクリッピングを貼る
#1563 第1段階。71eb6062。導入版の実測に従い、子の段に別時刻の帯があれば時刻維持、同時刻なら組をまとめて後ろへ送る。表示段を変えず描画順の制約を満たす。既存の組を壊す場合の代替配置は維持。2解像度、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_clip_paste.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-clip-order.md
allow: docs/codex/reports/images/issue-1645-clip-order.png
```
