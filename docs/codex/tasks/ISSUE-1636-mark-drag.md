# #1636 マークリストの右ドラッグ

第1段階。wave1226 79201da6。実機2.1.21aの同梱説明書と32件のマークを置いた専用場面で右ドラッグ、行の境界を確認。マークリストは右押下で配置メニューを即時表示せず、ドラッグ中は一覧を送り、クリックなら解放時に配置メニュー。行上は同梱説明書と文字列参照で確認したメモ変更と削除も表示し、別窓ではマークリスト側からダイアログを開く。見出しと行の寸法、表示と当たりを揃える。選択・時刻を変えずに送る。シーン・オブジェクトの従来操作も確認。2解像度と別窓、実機資料との比較、独立レビュー、CI。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_mark_dialog.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1636_mark_drag.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1636-mark-drag.md
allow: docs/codex/reports/images/issue-1636-mark-drag.png
```
