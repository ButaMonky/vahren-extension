# #1645 矩形選択と移動の確認範囲
ISSUE-1645-shift-box.md を引き継ぐ。第1段階、wave1226、起点8d3a8dfb。空白と段名からのCtrl＋Shift矩形選択、追加と設定対象の保持。既存キー選択への追加と帯本体クリックを維持。起点にもある既存試験1件の食い違いは矩形選択329に従い、固定帯を挟む2本と全3本を分けて位置と一括Undoを確認する。衝突処理は変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_shift_box.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-shift-box.md
allow: docs/codex/reports/images/issue-1645-shift-box.png
allow: prototypes/09_strategy/tests/editor_issue_1619_band_selection.gd
```
