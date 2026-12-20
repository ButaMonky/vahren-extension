# ISSUE-2229 実戦のDevourの命中光が対象に追従する

登録された既存Devourの2部品と、32px・9枚・該当画像が存在する場合だけ。異なる術者が持つ全登録分を追従し、対象死亡時にはその対象の発光だけを消去する。原作は6更新/枚。通常弾、異なる技、命中・HP・弾道、下見、色・座標の基準・同時8枠、配備、旧セーブは変更しない。

```scope
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_2229_devour_flash.gd
allow: docs/codex/tasks/ISSUE-2229-devour-flash-follow.md
allow: docs/codex/reports/2026-12-20_ISSUE-2229-devour-flash-follow.md
```
