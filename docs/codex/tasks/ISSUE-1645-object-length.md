# #1645 オブジェクトの長さを変更
#1563 第1段階、起点b7a11e19。比較10とAviUtl2 2.1.21a実測に基づき単独帯の0入力、秒の端数、後続帯で停止、終端と再生位置の追従、入力窓寸法を反映。区間変更・複数選択との混同を避け、明示した末尾の空き、他の帯・目印とキーを保護。2解像度、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_length_dialog.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_interval_length.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_object_length.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-object-length.md
allow: docs/codex/reports/images/issue-1645-object-length.png
```
