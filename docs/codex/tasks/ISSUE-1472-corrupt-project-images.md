# ISSUE-1472 戦略地図背景・勢力旗・紋章の破損を修復する

担当 Codex。起点 `c029156bfc8de51aac82a62a8e993c86b2eb2428`。枝 `codex/1472-corrupt-project-images`。関連 #1137、#1160、#228。

- 通常の作品検査と配布前の確認で、背景・旗・紋章を開けることを確認する。
- 同梱版の厳格読込と修復用読込で同じ画像検査を使う。既存の欄と素材選択で必要な箇所を置き換える。
- 欠落と破損の使い分け、正常な画像、再検査、別名保存、移設先の画像を試験する。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/tests/editor_issue_1137_project_asset_repair.gd
allow: docs/codex/tasks/ISSUE-1472-corrupt-project-images.md
allow: docs/codex/reports/2026-12-12_ISSUE-1472-corrupt-project-images.md
```
