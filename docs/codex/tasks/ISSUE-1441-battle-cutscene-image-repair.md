# ISSUE-1441 戦場演出の壊れた画像を作品検査から修復

- 担当 Codex。起点 `73d44692`、枝 `codex/1441-battle-cutscene-image-repair`。親 #1137、関連 #1160・#668・#1420・#1426。
- 同じ戦場を二拠点で共有し、演出帯の画像ファイルが存在するがデコード不能なとき、通常検査で両拠点の該当帯を案内する。選択した拠点だけ既存の修復窓から地図コピーを差し替える。
- 壊れた画像の配布と厳格読込を止め、編集用読込からは修復できる。正常な別の帯、元の地図と画像、相対パス制約を維持する。移設した戦場の同梱画像を演出ローダーで開く。
- 画面設計、画像の描画方式、音源の動作、地図・保存形式は変更しない。専用・関連試験、独立レビュー、報告、範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/tests/editor_issue_1441_battle_cutscene_image_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1441_battle_cutscene_image_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1441-battle-cutscene-image-repair.md
```
