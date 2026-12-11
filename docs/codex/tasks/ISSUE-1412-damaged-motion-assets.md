# ISSUE-1412 壊れた動きと部品画像を作品の検査から修復する

- 担当 Codex。起点 `cddde09128a2997eebefe3132fd1e23fa42b2ebb`。枝 `codex/1412-damaged-motion-assets`。親 #1137、完成チェック #1160。作者の承認済みの制作・修復経路に従う。
- 人材・兵種・演出で指定した動きの文書と画像について、実際に読めるものを使う。壊れた文書は既存の動き選択へ、壊れた部品は既存の部品の差し替えへ案内する。
- 作品の書き出しと厳格読込で未修復の同梱素材を拒み、制作で修復用に開けるようにする。同梱素材の場所の既存検査を保ち、元の作品・動きは保持する。
- 順序は再現試験、既存の作品素材検査・配布・読込での修正、修復して書き出し直した作品の再読込、関連試験と範囲検査、独立レビューとPR。制作画面の新設・見た目・操作の変更は対象外。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/tests/check_issue_1412_damaged_motion_assets.gd
allow: prototypes/09_strategy/tests/check_issue_1412_damaged_motion_assets.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1412.md
```
