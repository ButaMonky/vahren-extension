# #1645 押下中の帯の矢印操作
#1563 第1段階。7b0a4d93。実機2.1.21aの説明書111行、実測27操作。押下中の帯の左右は1フレーム、上下は1段、左右端はその端の時間のみ。ガイドから累積し、次のマウス移動でマウス基準に戻る。解放で確定、再生位置を保持。履歴、取消、実画面、独立レビュー。
移動確定時の誤差だけ補正し、先頭フレームで字幕が出て終了境界で消えることも確認。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_arrows.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-band-arrows.md
allow: docs/codex/reports/images/issue-1645-band-arrows.png
```
