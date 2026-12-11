# ISSUE-1137 戦場に埋めた演出の素材を修復する

担当 Codex。基準 `4a70a73fa0b9e543f86359d9465b79b16ac30baa`、枝 `codex/1137-embedded-map-assets`。作者の継続承認で登録。#1403 の再現を引き継ぐ。既存の修復画面と素材選択を再利用する。

- 通常の作品検査に、戦場の中で不足している素材の使用箇所を出す。同名の拠点や別のファイルと区別する。
- ギミックに埋めた演出の画像等の参照欄は、既存の素材選択で修復した戦場のコピーを作る。元の地図と素材は上書きせず、作品内の選んだ拠点だけを更新する。作者が同じ参照をまとめて直す操作を選んだ場合は、その同じ戦場への参照をまとめて更新する。
- 読込時に残っている地図内の素材を正しい元の場所から参照し、修復後の厳格な再読込・配布・移設が通る。古い検査行から別の欄を更新しない。検査が扱うメッセージ窓の画像・台詞の音声も戦場の共通素材走査で持ち運べること。専用のコマ素材や配置物の参照は検査で案内し、差し替えは現行の経路を維持する。
- 同じ戦場を使う同名の拠点を含む専用試験で、使用箇所への移動、画像の選び直し、非破壊、共有、再検査、厳格な再読込、配布と移設を確認。独立レビューと範囲検査を行う。

## 変更範囲

```scope
allow: prototypes/09_strategy/scripts/battle_cutscene.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_authoring.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_asset_repair_editor.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1137_map_asset_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1137_map_asset_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1137-map-asset-repair.md
```
