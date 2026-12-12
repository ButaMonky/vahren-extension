# ISSUE-1556 戦場地図の演出に埋め込んだ粒子PNGを修復する

- Codex、起点 `c8ae3892`、枝 `codex/1556-battle-particle-repair`。親 #1160、関連 #1137・#668・#1548。
- 戦場地図の戦略演出トラックの直下・入れ子にあるCPU粒子画像を対象にする。画像本体だけが欠けても、配布作品を作者用に開いて作品検査の正確な拠点・地図・ギミック・帯から修復へ進める。通常の地図読込と書き出しは破損した画像を使わない。
- 鍵のかかった帯は変更しない。既存の戦場素材のPNG選択を使い、正しい格子、支点、アニメーションの設定を保って対象画像だけ差し替える。元地図を上書きせず、選択した拠点の戦場参照を修復版へ切り替える。複数の欠落を順に直し、再検査・再配布・移設後の通常戦闘を照合する。
- 新しい画面や独立した地図エディターの操作は加えない。作品の修復経路と戦闘側の読込を対象とする。

```scope
allow: prototypes/09_strategy/scripts/battle_cutscene.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_asset_repair_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1556_battle_particle_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1556_battle_particle_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1556-battle-particle-repair.md
```
