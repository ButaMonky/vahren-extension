# ISSUE-1137 戦場に同梱したコマ画像と配置物の絵を修復する

担当 Codex。起点 `50e3a608548bdd4a7d09d9012cce808d79ee145f`、枝 `codex/1137-bundled-map-sheet-repair`。作者の継続承認で登録。#1406 の既存の作品検査、素材選択、戦場コピーを利用する。

- 地図で有効なギミックのコマ画像、配置物のコマ画像、静止画、向き別の接続絵の不足を、戦場・元の素材欄ごとに案内する。同名のギミックと接続方向を区別し、危険な参照と形の誤りは差し替えによる自動修復の対象外。
- 1枚のPNGを選んで戦場コピーの指定欄だけを修復できる。コマ数、足元、時間、区間を維持し、コマ数と画像幅が合わなければ拒否。ほかの未修復欄を残し、正常な同梱画像を維持。変更した地図でほかの不足も続けて直せる。
- 元ファイルの更新は行わない。拠点と戦場の同一性の再照合、明示した場合の共有先の更新、保存・配布は #1406 の規則を利用する。
- 専用試験で同名ギミック、コマ数の不一致、配置物の静止画・接続絵・コマ画像、複数の欠落からの段階修復、再検査・書き出し・移設、元のSHAの保持を確かめる。独立レビューと範囲検査を行う。

```scope
allow: prototypes/09_strategy/scripts/gimmick_sprite_assets.gd
allow: prototypes/09_strategy/scripts/object_loop_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/tests/editor_issue_1137_bundled_sheet_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1137_bundled_sheet_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1137-bundled-sheet-repair.md
```
