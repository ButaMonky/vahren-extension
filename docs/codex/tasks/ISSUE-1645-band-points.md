# #1645 帯の中間点と右クリック位置

#1563 第1段階。d938cc08。AviUtl2実機メニューの中間点追加・削除、帯上の表示と移動、右クリック位置と現在フレームの切替を分割にも適用する。既存の項目別キーを変えず帯の時間基準と履歴を使う。補間は第2段階。2解像度で表示と操作、独立レビュー、範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_points.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_points.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-band-points.md
allow: docs/codex/reports/images/issue-1645-band-points.png
```
