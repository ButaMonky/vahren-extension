# ISSUE-1504 同刻の橋崩落と増援から時間切れで章を再開する

担当 Codex。起点 `419c7852`、枝 `codex/1504-same-tick-timeout`。関連 #1115、#1121、#1132、#1160、#228。勝利経路 #1475、別作品の時間切れ #1415 を参照。

- 同刻の橋・増援・会話待ちを使う既存の試料と試験を共有する。勝利・敗北とは別の時間切れ分岐を設定し、時間切れ用の試料の制限時間と攻撃力は配布前に定める。
- 移設登録、会話待ち中のF5、別起動の通常タイトル、順番通りの会話送り、戦闘時計が制限に届いたことを確認する。
- 戦果画面経由で加算された戦果、守備側の領有、帰還兵、合図、章の復旧費を確認する。同じ戦果枠を2回開き、会話中のF5枠も開き、再適用されないことを照合する。
- 既存の勝利試験も再実行する。製品差分はこの範囲に含めない。

```scope
allow: prototypes/09_strategy/tests/check_issue_1115_same_tick_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1115_same_tick_timeout_resume.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1504-same-tick-timeout.md
```
