# #1645 端を押さえたままの修飾キーと左右キー
第1段階。wave1226 862c9d1a。AviUtl2 2.1.21a の単独・Ctrl複数選択、先にマウス移動した場合のShift＋左右を実測し、長さ保持と予告・履歴をマウス操作と共通化。Ctrlを後から押したときも実測に合わせる。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_edge_keys.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-edge-keys.md
allow: docs/codex/reports/images/issue-1645-edge-keys.png
```
