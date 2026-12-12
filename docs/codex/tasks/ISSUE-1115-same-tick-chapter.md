# ISSUE-1115 同じ刻みの戦闘イベントを章へ引き継ぐ

担当 Codex。起点 `fc881bc9af7720cd693374c29c3a243836ad898d`。枝 `codex/1115-same-tick-chapter`。先行 #1451、#801。調整 #228、完成 #1160。

- 既存の同刻イベント試料を移設し、戦闘中の実F5から再開して、勝利と崩落の合図で章を分岐する。
- 通常戦果を受け取った時点と章の会話で記録を照合する。固有戦果ログ、経験値、領有、部隊、復旧費の増分を調べる。通常タイトルから会話中の同じ枠を再開し、戦果と復旧費の再計上がないことを確かめる。
- 既存試験を拡張し、製品・画面・既存見本には手を加えない。

```scope
allow: prototypes/09_strategy/tests/check_issue_1115_same_tick_resume.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1115-same-tick-chapter.md
```
