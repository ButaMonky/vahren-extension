# #1645 選択した複数の帯を再生位置で分割
第1段階。b9ea69b9。AviUtl2 2.1.21aの編集メニューを実測。再生位置をまたぐ選択帯をまとめて分け、元の焦点とグループの左右を維持する。Sキーと編集メニューを共通化。既存の単独分割・中間点・トリムは維持。元に戻す・やり直し、関連試験、独立レビューと実画面。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_multi_split.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-multi-split.md
allow: docs/codex/reports/images/issue-1645-multi-split.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_split.gd
```
