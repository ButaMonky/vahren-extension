# #1645 エイリアスをファイルに保存

第1段階。a3dbd576。実機の右クリック項目、提供資料の保存先選択と同梱説明書のドロップを照合。選択した帯を任意の保存先へ、開発版の既存 .object 形式で保存。追加メニュー登録やクリップボードと分離し、時間軸へのドロップとメディアエクスプローラーからの配置、取消に接続する。AviUtl2のファイル互換は対象外。非表示無音の関連試験と実描画、独立レビュー、CI。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_alias.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_alias_file.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-alias-file.md
allow: docs/codex/reports/images/issue-1645-alias-file.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
```
