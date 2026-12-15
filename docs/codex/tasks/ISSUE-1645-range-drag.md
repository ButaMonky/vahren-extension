# #1645 Ctrl＋Shiftで帯の範囲を選択して移動
第1段階、wave1226、起点79ba2e53。実機矩形選択330・331の帯本体からの移動、設定対象・移動後の操作対象・再生位置保持、ガイド、取消を確認。既存キー選択への追加、空白と段名の矩形、通常のクリックとドラッグを維持。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_range_drag.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-range-drag.md
allow: docs/codex/reports/images/issue-1645-range-drag.png
```
