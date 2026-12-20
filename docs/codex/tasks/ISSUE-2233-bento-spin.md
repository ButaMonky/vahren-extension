# ISSUE-2233 弁当の描画の回転方向だけ原作に合わせる

- 起点 `fa64c53e112f01c52630f28954ab4bb2cb628838`。対象は既に配備されている `hk_b_bentou#b_bentou` の、確認済みの `throw`/`missile`/`d360=true`/`rotate=-60` と同じ部品だけ。余分な回転・誘導・波・方向引継ぎ・回転当たり判定を持つ場合は対象外。
- 登録時に描画用辞書だけ分離し、表示上の回転の符号を反転する。登録前の部品、DLL、当たり判定の向き、発射/追撃数・HP・軌跡、初回の基準角は変えない。未知の派生や同名の別グラフには適用しない。
- 原作0.67の局所描画頂点で回転方向を照合。EX実配備の通常発動は左右×距離で発生/HP/位置不変、対象だけ回転方向が変わる。素材なし独立Godot回帰113/113。原作全戦闘の実表示・GPU画素や初回基準角の一致は主張しない。元素材やPCの配備は変更しない。

```scope
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/tests/check_issue_2233_bento_spin.gd
allow: docs/codex/tasks/ISSUE-2233-bento-spin.md
allow: docs/codex/reports/2026-12-20_ISSUE-2233-bento-spin.md
```
