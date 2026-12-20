# ISSUE-2230 既存氷銃の光線の根元を透過する

原作式氷銃の通常と無音の完全な技識別子および対応する実際のパラメータだけ。根元の透明度をゼロ、先端の色と透明度を維持する。明示的に無効なら適用しない。同じ見た目のパラメータだけを共通解決入口で渡し、他の光線・弾道・幅・当たり・HP・音・配備データ・旧セーブは変更しない。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/scripts/strategy/classic_skill_playback_view.gd
allow: prototypes/09_strategy/tests/check_issue_2230_ray_gradient.gd
allow: docs/codex/tasks/ISSUE-2230-ice-ray-gradient.md
allow: docs/codex/reports/2026-12-20_ISSUE-2230-ice-ray-gradient.md
```
