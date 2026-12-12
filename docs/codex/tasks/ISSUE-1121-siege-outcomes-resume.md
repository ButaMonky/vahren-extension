# ISSUE-1121 移設作品の東西攻城決着とF5再開の受入

- 担当 Codex。起点 `bc803d81`、枝 `codex/1121-siege-outcomes-resume`。親 #1121・#1160、関連 #1132・#1124。先行 #1432・#1434、参照 #1151。
- 「返し潮の灯台」の既存作者画面での保存、書き出し、移設先での通常登録を再利用する。両勢力で通常タイトルから野戦、道の選択、城の公開、正しい方向から攻城する。
- 撤退は既存の受入結果を参照。勝利・敗北・時間切れをネイティブ戦闘の判定で得て、戦果画面のF5枠の再開と保存なしの対照を照合する。領有、資金、経験値、兵、戦果の履歴、勢力別の結末を確認する。
- 成果物は専用受入試験と報告書。製品、既存作品、既存試験を変更しない。起点の不具合が見つかったときは、再現条件を記録して修正を別に扱う。

```scope
allow: prototypes/09_strategy/tests/check_issue_1121_siege_outcomes_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1121_siege_outcomes_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1121-siege-outcomes-resume.md
```
