# ISSUE-1137 通常の作品検査から人材・兵種・勢力の素材を修復する

担当 Codex。起点 `b2b37c21d9a72e9bec1ee0d10e8ab239f11172d7`、枝 `codex/1137-project-asset-navigation`。作者の継続承認で登録。#1406・#1407 の戦場素材と #1385 の演出素材には既存の検査を使う。

- 戦略地図の背景、勢力の旗と紋章、人材の顔画像、人材と兵種の動きの文書・部品画像を、通常の「作品の検査」に表示する。既存の「問題の場所へ」と素材選択で修復する。勢力・人材・兵種・地図の絞り込みで見つかる。
- 同名の項目でも使用箇所を区別する。検査後に削除・作り直しされた欄や、外部の動き文書が変更された古い診断から誤った箇所を更新しない。
- 選んだ使用箇所だけを通常の差し替えで直す。動きの部品では元のJSONを保ち、修復した複製に切り替える。別の欄の素材は保持する。
- 専用試験で通常の検査・修復・保存・厳格再読込・配布・移設まで通す。既存の専用修復と演出素材の経路も回帰する。地形と技の外部素材は既存の作品形式・同梱処理と照合して別の範囲として扱う。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/tests/editor_issue_1137_project_asset_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1137_project_asset_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1137-project-asset-repair.md
```
