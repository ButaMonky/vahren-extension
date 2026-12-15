# #1645 #1646 共通設定からの右クリック操作
第1段階、wave1226、起点 b137516a。レイヤー編集のCtrl＋右クリックをAlt＋左で代用できること、レイヤー編集とカメラ・プレビュー映像面の中ボタン固有動作が右クリック代替より優先されることを確認し、差を修正。プレビュー統合・別窓、設定のオン・オフを検証。見た目や設定項目は変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_common_ops.gd
allow: prototypes/09_strategy/tests/editor_issue_1563_common_ops.gd
allow: prototypes/09_strategy/tests/editor_issue_1646_preview_lens.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-common-mouse.md
```
