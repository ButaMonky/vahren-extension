# ISSUE-2178 A4 終盤の戦況台詞の時計だけを原作に合わせる

talk_mood.original_late_clock が真偽値の真で設定された原作通常戦闘だけ。画面の残り秒数は変えず、五分の戦況が原作の10コマ単位時計で閾値に達したときに台詞予約を判断する。音声・履歴・無指定／特殊戦闘・時限判定・勝敗・A3・配備データを変えない。

```scope
allow: prototypes/09_strategy/scripts/battle_talk.gd
allow: prototypes/09_strategy/tests/check_issue_2178_original_late_clock.gd
allow: prototypes/09_strategy/tests/check_issue_2178_original_late_clock_battle.gd
allow: docs/codex/tasks/ISSUE-2178-a4-original-late-clock.md
allow: docs/codex/reports/2026-12-20_ISSUE-2178-a4-original-late-clock.md
```
