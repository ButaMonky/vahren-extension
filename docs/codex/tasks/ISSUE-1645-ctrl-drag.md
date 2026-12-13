# #1645 Ctrl選択とつかんだ帯の移動
第1段階。47698884。2.1.21aで移動後のfocus、削除対象と取り消しを測定。通常のクリック、組、取消を区別。関連入力、描画、独立レビュー、範囲検査とCI。
```scope
allow: prototypes/09_strategy/tests/editor_issue_1158_group_drag.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_ctrl_drag.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-ctrl-drag.md
allow: docs/codex/reports/images/issue-1645-ctrl-drag.png
```

旧1158の選択手順と移動後の検査を実機の選択規則に合わせる。固定帯・履歴・移動の検査を維持。
