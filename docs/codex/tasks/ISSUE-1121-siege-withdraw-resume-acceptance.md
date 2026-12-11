# ISSUE-1121 移設作品の東西攻城撤退とF5再開の受入

- 担当 Codex。起点 `5f472177`、枝 `codex/1121-siege-withdraw-resume-acceptance`。親 #1121・#1160、先行 #1431（野戦撤退）、#1415（野戦時間切れ）。#1151 は参照。
- 「返し潮の灯台」を作者画面から保存して登録用に書き出し、移設先で新規登録する。両勢力で通常タイトルから野戦に勝ち、地図を見直してから道を開き、城の公開と正しい攻城口を確認する。
- ネイティブ戦闘を開始し、戦闘中のEnterで手動撤退する。戦果画面のF5枠を通常タイトルから2度読み、保存なしの対照と帰還、戦果、専用会話と結末を照合する。
- 成果物は専用の受入試験と報告書。既存作品・製品・既存試験は編集しない。起点で不具合を再現したら別Issueに条件を記録する。

```scope
allow: prototypes/09_strategy/tests/check_issue_1121_siege_withdraw_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1121_siege_withdraw_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1121-siege-withdraw-resume-acceptance.md
```
