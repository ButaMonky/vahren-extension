# #1645 複数帯の長さ指定

#1563 第1段階。253589de。導入版2.1.21aで実測した複数選択の長さダイアログを右クリックと編集から開く。各開始を維持し、同じ段の次の開始で個別に止め、必要なら場面を延長。一括取消。単独と選択区間は維持。2解像度で描画、独立レビュー、範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_length_dialog.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_multi_length.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-multi-length.md
allow: docs/codex/reports/images/issue-1645-multi-length.png
```
