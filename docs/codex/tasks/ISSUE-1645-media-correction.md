# #1645 メディアの長さ補正
#1563 第1段階 起点95a0b624。[Dot比較](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7677780929)。実機2.1.21aの2秒WAVを30fpsで比較。80〜109（素材0.5〜1.5秒）を左50へ伸ばすとOFFで65〜109、ONで50〜94。右へ伸ばすと共に80〜124。空白、目盛、横倍率の共通設定。既定OFF。単独音声の端ドラッグ・下見・確定・取消と隣接制約。連動境界・手動数値変更・動画等は別途。2解像度、関連試験、範囲、独立レビュー、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_correction.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_media_correction.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-media-correction.md
allow: docs/codex/reports/images/issue-1645-media-correction.png
```
