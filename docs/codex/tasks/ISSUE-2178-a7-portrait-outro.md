# ISSUE-2178 A7 明示設定した台詞の欠落顔と死亡時の消え方を補う

作者が代替顔を指定した場合に限り、有効な顔がないときだけ利用する。死亡時の原寸フェードは厳密なtrueを設定し、戦闘不能かつHPゼロの話者だけ。生存と正HP撤退、既に消えた窓、既存の顔、声・A4の予約・配備データ・旧セーブは変えない。

```scope
allow: docs/codex/tasks/ISSUE-2178-a7-portrait-outro.md
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_2178_a7_portrait_outro.gd
```
