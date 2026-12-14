# #1645 選択破線の内外
第1段階。c64c1b7d。AviUtl2 2.1.21a で記録した移動確定後の帯を使い、選択枠の内外と左上の閉じ方を比較。段名・横罫線・スクロール中の位相を守る。隣接帯の配列順で外縁が隠れないこと。関連描画試験、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_outline.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_outline_fringe.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-outline-fringe.md
allow: docs/codex/reports/images/issue-1645-outline-fringe.png
```
