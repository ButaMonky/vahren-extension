# #1645 選択中の表示範囲と段カーソル
#1563 第1段階。d9b83e31。実測に基づき現在フレームの順逆送り・複数選択で横位置、縦位置、明示した段カーソルを維持。同一段の前後移動とは切り分ける。2解像度と独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_selection.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_selection_view.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-selection-view.md
allow: docs/codex/reports/images/issue-1645-selection-view.png
```
