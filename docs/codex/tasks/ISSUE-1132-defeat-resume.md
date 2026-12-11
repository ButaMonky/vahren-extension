# ISSUE-1132 敗北後の戦果を通常タイトルから再開する受入

- 担当 Codex、起点 `410c36185cb3a9d01d0140e18f485d83928aa479`、枝 `codex/1132-defeat-resume-acceptance`。親 #1160、先行調査 #1152。製品コードを変えず、既存の勝利側の再開と敗北・撤退の分岐試験を補う。
- 隔離した空の枠を使い、既存の作品をもとに通常出撃で本隊と別拠点の援軍を選んだ敗北を作る。実F5で保存した戦闘を決着後に戦略へ返し、戦果が保存されるか確かめる。
- 同じ戦果枠から通常タイトルで2回再開。保存なしの対照と、領有、帰還先・残存兵・経験値、敗北の会話、資金、次章を比較する。敗北会話中のF5から再開しても加算を重ねない。援軍の生存兵を含む対照を確かめる。
- 試験・報告書・範囲検査・独立レビューをPRに記録する。勝利、手動撤退、時間切れ、実マウス・別PCへの移設など既存の各記録と結果を混ぜない。

```scope
allow: prototypes/09_strategy/tests/editor_issue_1132_defeat_resume.gd
allow: prototypes/09_strategy/tests/editor_issue_1132_defeat_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1132-defeat-resume.md
```
