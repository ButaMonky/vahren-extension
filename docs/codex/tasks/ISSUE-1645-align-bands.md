# #1645 整列
#1563 第1段階。4077049b。導入版2.1.21aの整列6項目を編集・帯メニューに接続。全選択で最下段を基準に端変更、長さ維持の詰め、段内の均等配置。隣接する非選択帯を保護、一括取消。負時刻を許さない現行モデルでは0で停止。2解像度の実画面、実測比較、独立レビュー、範囲検査。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_alignment.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_align_bands.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-align-bands.md
allow: docs/codex/reports/images/issue-1645-align-bands.png
```
