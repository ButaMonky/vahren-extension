# ISSUE-1506 同じ水路戦で敗北・撤退を含む四つの章分岐を確認する

担当 Codex。起点 `83071596`、枝 `codex/1506-same-tick-four-outcomes`。関連 #1115、#1121、#1132、#1160、#228。先行 #1505。

- 橋崩落・増援・クリック待ちの台本、移設・登録・別起動のF5経路を共有し、四つの決着の章ノードを区別する。
- 守備側の勝利は試験作品の兵種設定で実際の戦闘を進める。手動撤退は戦闘継続中の本来のEnter操作で行う。
- 各決着の戦果、合図、帰還、経験値、章の資金加算と再開時の保存内容を照合する。
- Windowsの隔離プロフィールで新規2経路と既存2経路を確認し、検査と独立レビューの結果を報告する。

```scope
allow: prototypes/09_strategy/tests/check_issue_1115_same_tick_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1115_same_tick_timeout_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1115_same_tick_defeat_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1115_same_tick_withdraw_resume.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1506-same-tick-four-outcomes.md
```
