# ISSUE-1518 演出の追加画像形式を作品検査で修復する

担当 Codex。起点 fc8de63b、枝 codex/1518-cutscene-image-repair。親 #1137、関連 #1160・#1517。

- 演出の背景・立ち絵画像は作品検査から対応する画像形式を選んで差し替える。戦場の埋め込み演出を含む。
- 画像の中身を検査してから参照を変える。PNG専用のマスク、コマ、地図素材の範囲を保持する。
- 同じ参照の一括差し替えでは、選んだ画像を使えない箇所が含まれる場合は、全部の参照を保持する。通常の保存・再検査・再配布・章下見まで確認する。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_asset_repair_editor.gd
allow: prototypes/09_strategy/tests/editor_scenario_asset_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1441_battle_cutscene_image_repair.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1518-cutscene-image-repair.md
```