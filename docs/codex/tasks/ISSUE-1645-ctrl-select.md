# #1645 レイヤー編集の空白でCtrlを押してオブジェクト選択
第1段階、wave1226、起点 d4bf736b。メニューを開く時点のCtrlで親項目の有効無効を決める。子4件を実機記録に合わせる。上部編集・選択処理・Ctrl右ドラッグは維持。通常、Ctrl、途中の修飾変更、表示、全選択を照合。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_view_drag.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_blank_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_ctrl_select.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-ctrl-select.md
allow: docs/codex/reports/images/issue-1645-ctrl-select-normal.png
allow: docs/codex/reports/images/issue-1645-ctrl-select-ctrl.png
```
