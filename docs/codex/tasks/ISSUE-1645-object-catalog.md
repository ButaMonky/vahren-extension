# #1645 オブジェクト追加メニュー設定の既定一覧

第1段階 #1563。起点52a6852d、宣言 #228 コメント7732837400。実寸比較1642/追加一覧2314/items.tsvとsettings.pngを照合し、設定一覧の149行・順序・ラベル・検索初期表示を再現する。帯と効果は既存の適用先に限定し、追加5行の状態の保存・復元と他のメニューへの混入防止を検査する。未確認の出力切替や描画処理、Dot担当は変更しない。専用・関連試験、独立レビュー、実機比較を行う。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_menu_order.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_catalog.json
allow: prototypes/09_strategy/scripts/strategy/cutscene_curve_menu_settings.gd
allow: prototypes/09_strategy/tests/editor_issue_1563_menu_settings.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_object_catalog.gd
allow: docs/codex/reports/images/issue-1645-object-catalog.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-object-catalog.md
```
