# ISSUE-2260 原作互換の術者画像の左右向きを合わせる

明示真偽値の vt_caster_mirror_uv が真の、通常型の術者画像@@だけ。既存の弾の向きに応じて画像をローカル横方向に反転し、回転の中心、拡縮、座標と陣営別画像を維持。普通のPNG、固定方向、発動と当たり判定、下見、腕位置、術者が倒れた後、既存データ、旧セーブは対象外。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/tests/classic_caster_mirror_test.gd
allow: docs/codex/tasks/ISSUE-2260-ordinary-caster-mirror.md
allow: docs/codex/reports/2026-12-20_ISSUE-2260-ordinary-caster-mirror.md
```
