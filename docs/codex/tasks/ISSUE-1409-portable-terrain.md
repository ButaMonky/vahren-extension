# ISSUE-1409 独自地形を戦場と一緒に持ち運ぶ

担当 Codex。起点 `5a91a114fcef9d18c1d8363f0d538fa11b9e234a`、枝 `codex/1409-portable-terrain`。作者の継続承認で登録。[再現 #1410](https://github.com/ButaMonky/vahren-extension/pull/1410)と #1409 を引き継ぐ。既存の作品検査・戦場の素材選択を使う。

- 作者の地形定義・改名履歴と解決されたタイル層・PNGを任意項目で戦場に同梱する。外部PNGは既存の隣接パスの規則、既存地図は従来の読込。地図固有の設定を最後に適用する。独自IDと既存IDの両方を扱う。
- 移設先の通常戦闘・地図切替・マップ制作と下見で、同じ世界名でも地図ごとのデータを選ぶ。初期戦場・切替先とともにF5に保持し、移設した先で切替前後から再開できる。
- 作品の検査で不正な地形の場所とPNGの欠落を報告し、無効なままの配布を拒む。元の素材・既存作品を書き換えない。修復・別名保存・移設を受け入れる。
- 専用の作者／受取試験で、独自ライブラリが無い場合と同名の別ライブラリがある場合、同じ世界名の2戦場を移設して切替とF5を確認。マップ書き出し・再読込と既存照合値7本も確認する。独立レビュー後に取り込む。

```scope
allow: prototypes/09_strategy/scripts/terrain_map_assets.gd
allow: prototypes/09_strategy/scripts/terrain_map_assets.gd.uid
allow: prototypes/09_strategy/scripts/battle_map.gd
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/data_loader.gd
allow: prototypes/09_strategy/scripts/event_runner.gd
allow: prototypes/09_strategy/scripts/main.gd
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/editor_files.gd
allow: prototypes/09_strategy/scripts/editor/autosave.gd
allow: prototypes/09_strategy/scripts/editor/work_archive.gd
allow: prototypes/09_strategy/scripts/editor/terrain_rename.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/check_issue_1409_portable_terrain.gd
allow: prototypes/09_strategy/tests/check_issue_1409_portable_terrain.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1409.md
```
