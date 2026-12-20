# ISSUE-2253 明示した1型カットインだけ出入りを原作式にする

1型で厳密な真偽値を指定したときだけ、画面内でフェードインし、外へ滑りながら消える。停止期間、明示残像の既存処理、未指定・無効、他型や別の停止理由、配備データ、旧セーブは変えない。既定の残像数や原作の通常戦闘再開時刻は別検証。

```scope
allow: docs/codex/tasks/ISSUE-2253-type1-cutin-presentation.md
allow: prototypes/09_strategy/scripts/battle_cutin.gd
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/tests/check_issue_2253_type1_opt_in.gd
```
