# ISSUE-2290 RUの該当レーザーだけ幅0から拡大表示

担当4番、開始 `a3bab37f5d852479f90b3895aaffcd298aaf904e`、隔離 `dot/2290-ru-laser-draw`。

原作互換の正規参照 hk_b_sakenomi#b_sakenomi_nt7 と元の定義が完全一致する弾だけ、既存の実活動番号を参照し、出現直後は幅0、3活動ごとに幅が増える表示にする。実戦のNativeへ渡す寸法、当たり、HP、弾の位置・発生・寿命、他技・既存の鞭/Abe処理、素材/配備/旧保存を変更しない。既存機能のないDLL・欠測時は従来表示。同一IDや似た画像の別部品へ一般化しない。通常Canvas差、素材不要のスコープ・欠測・他技・同じフレーム二描画、HP等の時系列を検証する。

```scope
allow: docs/codex/tasks/ISSUE-2290-ru-laser-width.md
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_2290_ru_laser_width.gd
```
