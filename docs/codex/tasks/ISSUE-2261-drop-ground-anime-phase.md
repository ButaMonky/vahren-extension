# ISSUE-2261 落下後の描画時計を実活動に合わせ、欠番後の描画を保持

担当1番、開始 `c85a13dcc3817a69ba608ceabbbe2e6ee2e8160d`、隔離 `codex/issue-2261-drop-ground-anime-phase`。先行 #2593 の拡大補正を保全。

実活動番号を使う厳密な移植落下部品（10コマ、間隔4、正方向の落下、確認した形状）の描画コマ選択だけを調整し、着地後の空きスロットを別のコマで再発光させない。画像スロットの並び、通常ループ、別技、負の速度・非落下・未指定、弾の登録、寿命、当たり、HP、保存形式を変更しない。通常発動と実GPU、フレーム飛び・場面切替、素材なしの時系列、および先行回帰を確認する。私用変換・配備・素材とNative DLLの変更なし。

```scope
allow: docs/codex/tasks/ISSUE-2261-drop-ground-anime-phase.md
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/strategy/classic_skill_playback_view.gd
allow: prototypes/09_strategy/tests/test_classic_drop_ground_anime_phase_2261.gd
```
