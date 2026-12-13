# #1645 選択範囲を切り取り・切り取りして詰める
#1563 第1段階。cddb9a11。導入版2.1.21aで実測。編集・余白メニューから選択フレーム両端を含む区間を切り取る。既存分割の素材時刻と曲線保持を共用。鍵付き段は残す。後続移動と通常貼り付け、履歴を2解像度で確認し独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_range_cut.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_range_cut.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-range-cut.md
allow: docs/codex/reports/images/issue-1645-range-cut.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
```
