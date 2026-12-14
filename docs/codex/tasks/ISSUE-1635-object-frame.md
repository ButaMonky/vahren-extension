# #1635 現在のフレームのオブジェクトリスト
第1段階。wave1226 3912857e。実機2.1.21aと説明書に合わせ、フレームに重なる帯をレイヤー順に表示。現在フレーム選択と同じ開始・終了判定を共用する。非表示・鍵も操作できる。再生・前後シーク・最終コマ・編集後の同期、右ボタンドラッグとメニュー、見出し・28px行・小ボタン、2解像度と別窓を確認。既存の表示名試験は全6本が重なる1秒で実行し全件と絞り込みの期待値を維持、0秒の新しい条件も検証。実機比較、独立レビュー、CI。再生エンジンや保存対象は変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_selection.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_object_frame.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_object_labels.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1635-object-frame.md
allow: docs/codex/reports/images/issue-1635-object-frame.png
```
