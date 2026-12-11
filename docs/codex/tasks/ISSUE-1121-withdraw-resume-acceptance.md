# ISSUE-1121 登録した作品の手動撤退を保存・再開する

- 担当 Codex。起点 `b0866e06`、枝 `codex/1121-withdraw-resume-acceptance`。親 #1121・#1160、先行 #1415。#1151 は参照。
- 「返し潮の灯台」を作者画面から保存し、登録用に書き出した作品を移設し、元の保存作品を外す。通常のゲーム選択で登録する。
- 両勢力の野戦で戦闘中に撤退し、直接進む対照と、戦果画面でF5保存して同じ枠を通常タイトルから2回開く経路を検証する。生存兵、帰還先、領有、経験値、資金、専用台詞・結末を照合する。時間切れや敗北の分岐と区別する。
- 製品・既存合格試験は編集しない。不具合を再現した場合は別Issueに条件を記録。

```scope
allow: prototypes/09_strategy/tests/check_issue_1121_withdraw_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1121_withdraw_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1121-withdraw-resume-acceptance.md
```
