# #1645 区間と帯の長さ指定

#1563 第1段階。a8d7af11。オブジェクト設定の時間バーから選択区間、上部編集と帯の右クリックから単独の帯の長さを指定。秒数・フレーム数・OKと閉じる操作。区間以降の点と終端を同じ量移動、衝突と鍵を尊重、取り消しとやり直し。2解像度で描画、独立レビュー、範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_length_dialog.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_interval_length.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-interval-length.md
allow: docs/codex/reports/images/issue-1645-interval-length.png
```
