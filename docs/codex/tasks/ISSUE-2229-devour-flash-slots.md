# ISSUE-2229 Devourの同一対象に出る命中光を最新8件にする

担当6番、開始 `a3bab37f5d852479f90b3895aaffcd298aaf904e`、作業 `dot/2229-devour-flash-slots`。

既存のDevour互換判定に入る、対象ユニットが明示された表示だけ。同一対象の9件目が追加されたとき、その対象の最古の記録だけを外し、最新8件を維持する。他対象・別種類・時相・Native/DLL・HP/位置/命中・本体表示は変更しない。7/8/9/10、別対象、別flash、死亡・ID再利用、表示時刻と通常GPU、対象外対照を確認。原作素材・配備ファイルは公開せず、セーブは対象外。

```scope
allow: docs/codex/tasks/ISSUE-2229-devour-flash-slots.md
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_2229_devour_flash_slots.gd
```
