# ISSUE-2229 ミシャの命中光だけ白にそろえる

原作で白く描くミシャの命中光2部品（通常と消音版）を、原作式描画・画像名・コマ数・元の弾色がすべて一致する場合だけ白とする。弾本体の灰色、α、寿命、座標、ヒット・HP、モーション、他の光・素材、旧セーブは変更しない。

```scope
allow: docs/codex/tasks/ISSUE-2229-misya-hit-light.md
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/tests/check_issue_2229_misya_light.gd
```
