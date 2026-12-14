# #1645 時間目盛りの両端
第1段階。0e6deda1。AviUtl2の作者提供画面で確認した左右の時刻の部分表示を再現。横移動中の目盛りとシーン見出し、縦スクロールバーを保護し、フレーム表記と代替書体も確認。実画面、独立レビュー、範囲検査とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_ruler_clip.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-ruler-clip.md
allow: docs/codex/reports/images/issue-1645-ruler-clip.png
```
