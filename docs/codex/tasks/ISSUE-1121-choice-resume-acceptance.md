# ISSUE-1121 移設作品の道を選ぶ場面と開通後のF5再開

- 担当 Codex。起点 `dfba4341`、枝 `codex/1121-choice-resume-acceptance`。親 #1121・#1160、先行 #1432。
- 「返し潮の灯台」を作者画面で保存し、移設先で通常登録する。東西で通常の野戦に勝利した同一作品の、選択待ち、地図を見直した直後、道を開いた直後、指揮・合図塔・レンの移管直後でF5し、通常タイトルから再開する。
- 復帰した選択肢・台詞・判定値、道の状態、移管履歴、反対側の道と関係のない拠点の状態を照合する。攻城撤退の伴う保存なしの対照と比較し、終端まで進む。
- 専用受入試験と報告書のみ。製品、既存作品、既存試験は変更しない。不具合を見つけたら別Issueに再現を記録する。

```scope
allow: prototypes/09_strategy/tests/check_issue_1121_choice_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1121_choice_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1121-choice-resume-acceptance.md
```
